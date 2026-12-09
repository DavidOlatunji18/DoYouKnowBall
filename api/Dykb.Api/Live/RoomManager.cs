using System.Collections.Concurrent;
using Dykb.Api.Data;
using Dykb.Api.Dtos;
using Dykb.Api.Models;
using Dykb.Api.Services;
using Microsoft.AspNetCore.SignalR;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;

namespace Dykb.Api.Live;

/// <summary>
/// Runs live head-to-head games. Rooms live in this server's memory: a room has a short code,
/// 2 to 8 players and a host who picks the category and starts. The server runs each game's
/// clock, so every player gets each question at the same moment and answers are timed here,
/// never trusted from a phone. When a game ends, each player's result is saved as an ordinary
/// <see cref="GameSession"/>, so XP, history and leaderboards count it like a solo round.
/// </summary>
/// <remarks>
/// Rooms are kept in memory, so this works on a single server. Running several would need a
/// shared backplane (Azure SignalR Service or Redis) and rooms stored outside the process.
/// </remarks>
public class RoomManager(
    IHubContext<GameHub> hub,
    IServiceScopeFactory scopes,
    IOptions<LiveGameOptions> options,
    ILogger<RoomManager> logger)
{
    public const int MinPlayers = 2;
    public const int MaxPlayers = 8;
    public const int CodeLength = 6;

    /// <summary>Points for a right answer: this much, plus up to <see cref="SpeedBonus"/> for answering fast.</summary>
    public const int CorrectPoints = 50;
    public const int SpeedBonus = 50;

    // No 0/O or 1/I, so codes are easy to read out loud and type.
    private const string CodeAlphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

    private readonly LiveGameOptions _options = options.Value;
    private readonly ConcurrentDictionary<string, Room> _rooms = new();
    private readonly ConcurrentDictionary<int, string> _roomByUser = new();
    private readonly ConcurrentDictionary<string, int> _userByConnection = new();

    public int RoomCount => _rooms.Count;

    public async Task<RoomDto> CreateAsync(int userId, string connectionId, int categoryId)
    {
        await LeaveCurrentRoomAsync(userId);
        var category = await LoadCategoryAsync(categoryId);
        var player = await LoadPlayerAsync(userId, connectionId, joinOrder: 0);

        Room room;
        do
        {
            room = new Room { Code = NewCode() };
        } while (!_rooms.TryAdd(room.Code, room));

        await room.Gate.WaitAsync();
        try
        {
            room.HostUserId = userId;
            room.NextJoinOrder = 1;
            ApplyCategory(room, category);
            room.Players.Add(player);
            await AttachAsync(room, player);
            return ToDto(room);
        }
        finally
        {
            room.Gate.Release();
        }
    }

    /// <summary>Joins a room in its lobby, or reconnects to one the player is already in, mid-game too.</summary>
    public async Task<RoomDto> JoinAsync(int userId, string connectionId, string code)
    {
        code = code.Trim().ToUpperInvariant();
        if (_roomByUser.TryGetValue(userId, out var current) && current != code)
            await LeaveAsync(userId);

        if (!_rooms.TryGetValue(code, out var room))
            throw new HubException("No room with that code. Check it and try again.");

        // Looked up before taking the room's gate, so the room never waits on the database.
        var newcomer = await LoadPlayerAsync(userId, connectionId, joinOrder: 0);

        await room.Gate.WaitAsync();
        try
        {
            if (room.Closed)
                throw new HubException("No room with that code. Check it and try again.");

            var player = room.Find(userId);
            if (player is { Left: false })
            {
                await ReconnectAsync(room, player, connectionId);
                return ToDto(room);
            }

            if (room.Kicked.Contains(userId))
                throw new HubException("The host removed you from this room.");
            if (room.State != RoomState.Lobby)
                throw new HubException("That game has already started.");
            if (room.Players.Count >= MaxPlayers)
                throw new HubException("That room is full.");

            player = new RoomPlayer
            {
                UserId = userId,
                DisplayName = newcomer.DisplayName,
                Level = newcomer.Level,
                JoinOrder = room.NextJoinOrder++,
                ConnectionId = connectionId,
            };
            room.Players.Add(player);
            await AttachAsync(room, player);
            await BroadcastRoomAsync(room);
            return ToDto(room);
        }
        finally
        {
            room.Gate.Release();
        }
    }

    public async Task<RoomDto> ChangeCategoryAsync(int userId, int categoryId)
    {
        var room = RoomOf(userId);
        var category = await LoadCategoryAsync(categoryId);

        await room.Gate.WaitAsync();
        try
        {
            RequireHost(room, userId);
            if (room.State != RoomState.Lobby)
                throw new HubException("You can't change the category during a game.");
            ApplyCategory(room, category);
            await BroadcastRoomAsync(room);
            return ToDto(room);
        }
        finally
        {
            room.Gate.Release();
        }
    }

    /// <summary>
    /// The host removes a player from the lobby, for when a code reaches someone it shouldn't.
    /// They're told why, and can't rejoin this room.
    /// </summary>
    public async Task KickAsync(int hostUserId, int userId)
    {
        var room = RoomOf(hostUserId);
        await room.Gate.WaitAsync();
        try
        {
            RequireHost(room, hostUserId);
            if (userId == hostUserId)
                throw new HubException("You can't remove yourself. Leave the room instead.");
            if (room.State != RoomState.Lobby)
                throw new HubException("You can only remove players before the game starts.");
            var player = room.Find(userId) ?? throw new HubException("That player isn't in this room.");

            if (player.ConnectionId != null)
                await hub.Clients.Client(player.ConnectionId)
                    .SendAsync(LiveEvents.Kicked, "The host removed you from the room.");
            await DetachAsync(room, player);
            room.Players.Remove(player);
            room.Kicked.Add(userId);
            _roomByUser.TryRemove(new KeyValuePair<int, string>(userId, room.Code));
            await BroadcastRoomAsync(room);
        }
        finally
        {
            room.Gate.Release();
        }
    }

    public async Task StartAsync(int userId)
    {
        var room = RoomOf(userId);
        await room.Gate.WaitAsync();
        try
        {
            RequireHost(room, userId);
            if (room.State != RoomState.Lobby)
                throw new HubException("The game has already started.");
            if (room.Players.Count(p => p.Active) < MinPlayers)
                throw new HubException($"You need at least {MinPlayers} players to start.");

            room.Questions = await LoadQuestionsAsync(room.CategoryId);
            room.QuestionIndex = -1;
            room.QuestionOpen = false;
            foreach (var p in room.Players)
            {
                p.Points = 0;
                p.CorrectCount = 0;
                p.Rank = 1;
            }
            room.State = RoomState.Playing;

            await Group(room).SendAsync(LiveEvents.GameStarting,
                new GameStartingDto(Ms(_options.BeforeStart), room.Questions.Count));
        }
        finally
        {
            room.Gate.Release();
        }

        // The loop outlives this hub call; it takes the room's gate for each step.
        _ = Task.Run(() => RunGameAsync(room));
    }

    /// <summary>Locks in a player's answer. Whether it was right is only revealed when time's up.</summary>
    public async Task AnswerAsync(int userId, int questionNumber, int selectedIndex)
    {
        var room = RoomOf(userId);
        await room.Gate.WaitAsync();
        try
        {
            var player = room.Find(userId);
            if (room.State != RoomState.Playing || player is not { Active: true })
                throw new HubException("You're not in a game right now.");
            if (!room.QuestionOpen || questionNumber != room.QuestionIndex + 1)
                throw new HubException("Time's up for that question.");
            if (selectedIndex is < 0 or > 3)
                throw new HubException("Pick one of the four answers.");
            if (room.Answers.ContainsKey(userId))
                throw new HubException("You've already locked in an answer.");

            room.Answers[userId] = new LiveAnswer(selectedIndex, DateTime.UtcNow - room.QuestionStartedAt);
            await Group(room).SendAsync(LiveEvents.PlayersAnswered, AnsweredDto(room));
            CheckAllAnswered(room);
        }
        finally
        {
            room.Gate.Release();
        }
    }

    /// <summary>
    /// Leaves on purpose. In the lobby the seat is freed; mid-game the player is out of this game
    /// and it isn't saved for them. The host role passes to the next player who joined.
    /// </summary>
    public async Task LeaveAsync(int userId)
    {
        if (!_roomByUser.TryRemove(userId, out var code) || !_rooms.TryGetValue(code, out var room))
            return;

        await room.Gate.WaitAsync();
        try
        {
            var player = room.Find(userId);
            if (player == null)
                return;
            await DetachAsync(room, player);

            if (room.State == RoomState.Lobby)
                room.Players.Remove(player);
            else
                player.Left = true;
            await AfterPlayerGoneAsync(room, userId);
        }
        finally
        {
            room.Gate.Release();
        }
    }

    /// <summary>
    /// A dropped connection. In the lobby it frees the seat; mid-game the seat is kept so the player
    /// can rejoin with the code, and the game stops waiting for their answers meanwhile.
    /// </summary>
    public async Task DisconnectedAsync(string connectionId)
    {
        if (!_userByConnection.TryRemove(connectionId, out var userId)
            || !_roomByUser.TryGetValue(userId, out var code)
            || !_rooms.TryGetValue(code, out var room))
            return;

        await room.Gate.WaitAsync();
        try
        {
            var player = room.Find(userId);
            // A newer connection (the player rejoined from another tab) has already replaced this one.
            if (player == null || player.ConnectionId != connectionId)
                return;
            player.ConnectionId = null;

            if (room.State == RoomState.Lobby)
            {
                room.Players.Remove(player);
                _roomByUser.TryRemove(new KeyValuePair<int, string>(userId, code));
            }
            await AfterPlayerGoneAsync(room, userId);
        }
        finally
        {
            room.Gate.Release();
        }
    }

    /// <summary>Points for one answer: 50 for being right, plus up to 50 more the faster it came.</summary>
    public static int PointsFor(bool correct, TimeSpan elapsed, TimeSpan limit)
    {
        if (!correct)
            return 0;
        var timeLeft = Math.Clamp(1 - elapsed / limit, 0, 1);
        return CorrectPoints + (int)Math.Round(SpeedBonus * timeLeft);
    }

    /// <summary>Competition ranking (1, 2, 2, 4) by points, for players still in the game.</summary>
    public static void Rank(IEnumerable<RoomPlayer> players)
    {
        var ordered = players.OrderByDescending(p => p.Points).ToList();
        for (var i = 0; i < ordered.Count; i++)
            ordered[i].Rank = i > 0 && ordered[i].Points == ordered[i - 1].Points ? ordered[i - 1].Rank : i + 1;
    }

    private async Task RunGameAsync(Room room)
    {
        try
        {
            await Task.Delay(_options.BeforeStart);
            for (var i = 0; i < room.Questions.Count; i++)
            {
                Task allAnswered;
                await room.Gate.WaitAsync();
                try
                {
                    if (room.Closed)
                        return;
                    room.QuestionIndex = i;
                    room.Answers.Clear();
                    room.QuestionOpen = true;
                    room.QuestionStartedAt = DateTime.UtcNow;
                    room.AllAnswered = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
                    allAnswered = room.AllAnswered.Task;
                    await Group(room).SendAsync(LiveEvents.QuestionStarted, QuestionDto(room, _options.QuestionTime));
                }
                finally
                {
                    room.Gate.Release();
                }

                await Task.WhenAny(allAnswered, Task.Delay(_options.QuestionTime));

                await room.Gate.WaitAsync();
                try
                {
                    if (room.Closed)
                        return;
                    room.QuestionOpen = false;
                    await Group(room).SendAsync(LiveEvents.QuestionEnded, ScoreQuestion(room));
                }
                finally
                {
                    room.Gate.Release();
                }

                await Task.Delay(_options.BetweenQuestions);
            }

            await room.Gate.WaitAsync();
            try
            {
                if (room.Closed)
                    return;
                var result = await SaveResultsAsync(room);
                ReturnToLobby(room);
                await Group(room).SendAsync(LiveEvents.GameOver, result);
                if (room.Players.Count == 0)
                    Close(room);
                else
                    await BroadcastRoomAsync(room);
            }
            finally
            {
                room.Gate.Release();
            }
        }
        catch (Exception e)
        {
            logger.LogError(e, "Live game in room {Code} failed", room.Code);
            await room.Gate.WaitAsync();
            try
            {
                await Group(room).SendAsync(LiveEvents.RoomClosed, "Something went wrong with this game.");
                Close(room);
            }
            finally
            {
                room.Gate.Release();
            }
        }
    }

    private QuestionResultDto ScoreQuestion(Room room)
    {
        var question = room.Questions[room.QuestionIndex];
        var players = room.Players.Where(p => p.InGame).ToList();
        var previousRank = players.ToDictionary(p => p.UserId, p => p.Rank);
        var picks = new int[4];
        var gained = new Dictionary<int, int>();

        foreach (var p in players)
        {
            if (!room.Answers.TryGetValue(p.UserId, out var answer))
                continue;
            picks[answer.SelectedIndex]++;
            var correct = answer.SelectedIndex == question.CorrectIndex;
            gained[p.UserId] = PointsFor(correct, answer.Elapsed, _options.QuestionTime);
            p.Points += gained[p.UserId];
            if (correct)
                p.CorrectCount++;
        }
        Rank(players);

        var standings = players
            .OrderBy(p => p.Rank).ThenBy(p => p.JoinOrder)
            .Select(p =>
            {
                room.Answers.TryGetValue(p.UserId, out var a);
                return new LiveStandingDto(p.Rank, previousRank[p.UserId], p.UserId, p.DisplayName, p.Points,
                    gained.GetValueOrDefault(p.UserId), a?.SelectedIndex == question.CorrectIndex, a?.SelectedIndex);
            })
            .ToList();
        return new QuestionResultDto(room.QuestionIndex + 1, room.Questions.Count, question.CorrectIndex, picks,
            standings, Ms(_options.BetweenQuestions));
    }

    /// <summary>Saves the game for everyone who stayed to the end, and builds the final standings.</summary>
    private async Task<GameOverDto> SaveResultsAsync(Room room)
    {
        var players = room.Players.Where(p => p.InGame).OrderBy(p => p.Rank).ThenBy(p => p.JoinOrder).ToList();
        var total = room.Questions.Count;
        var standings = new List<FinalStandingDto>();

        using var scope = scopes.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var now = DateTime.UtcNow;
        foreach (var p in players)
        {
            var xp = Levels.ForRound(p.CorrectCount, total).Total;
            db.GameSessions.Add(new GameSession
            {
                UserId = p.UserId,
                CategoryId = room.CategoryId,
                Score = p.CorrectCount,
                Total = total,
                XpEarned = xp,
                PlayedAt = now,
            });
            standings.Add(new FinalStandingDto(p.Rank, p.UserId, p.DisplayName, p.Points, p.CorrectCount, xp));
        }
        await db.SaveChangesAsync();

        // Levels may have gone up; the lobby shows them for the rematch.
        var ids = players.Select(p => p.UserId).ToList();
        var xpByUser = await db.GameSessions
            .Where(g => ids.Contains(g.UserId))
            .GroupBy(g => g.UserId)
            .Select(g => new { g.Key, Xp = g.Sum(s => s.XpEarned) })
            .ToDictionaryAsync(x => x.Key, x => x.Xp);
        foreach (var p in players)
            p.Level = Levels.LevelFor(xpByUser.GetValueOrDefault(p.UserId));

        return new GameOverDto(total, standings);
    }

    /// <summary>After a game: players who left or dropped out lose their seats; the rest stay for a rematch.</summary>
    private void ReturnToLobby(Room room)
    {
        foreach (var gone in room.Players.Where(p => !p.Active).ToList())
        {
            room.Players.Remove(gone);
            _roomByUser.TryRemove(new KeyValuePair<int, string>(gone.UserId, room.Code));
        }
        room.State = RoomState.Lobby;
        room.Questions = [];
        room.QuestionIndex = -1;
        room.QuestionOpen = false;
        room.Answers.Clear();
        if (room.Players.Count > 0 && room.Find(room.HostUserId) == null)
            room.HostUserId = room.Players.MinBy(p => p.JoinOrder)!.UserId;
    }

    private async Task AfterPlayerGoneAsync(Room room, int userId)
    {
        var remaining = room.Players.Where(p => p.Active).ToList();
        if (remaining.Count == 0 && (room.State == RoomState.Lobby || room.Players.All(p => p.Left)))
        {
            Close(room);
            return;
        }
        if (room.HostUserId == userId && remaining.Count > 0)
            room.HostUserId = remaining.MinBy(p => p.JoinOrder)!.UserId;

        await BroadcastRoomAsync(room);
        if (room.State == RoomState.Playing && room.QuestionOpen)
        {
            await Group(room).SendAsync(LiveEvents.PlayersAnswered, AnsweredDto(room));
            CheckAllAnswered(room);
        }
    }

    private async Task ReconnectAsync(Room room, RoomPlayer player, string connectionId)
    {
        if (player.ConnectionId != null && player.ConnectionId != connectionId)
        {
            await hub.Groups.RemoveFromGroupAsync(player.ConnectionId, room.Code);
            _userByConnection.TryRemove(player.ConnectionId, out _);
        }
        player.ConnectionId = connectionId;
        await AttachAsync(room, player);
        await BroadcastRoomAsync(room);

        if (room.State == RoomState.Playing && room.QuestionOpen && !room.Answers.ContainsKey(player.UserId))
        {
            var left = _options.QuestionTime - (DateTime.UtcNow - room.QuestionStartedAt);
            await hub.Clients.Client(connectionId).SendAsync(LiveEvents.QuestionStarted, QuestionDto(room, left));
        }
    }

    private async Task AttachAsync(Room room, RoomPlayer player)
    {
        _roomByUser[player.UserId] = room.Code;
        _userByConnection[player.ConnectionId!] = player.UserId;
        await hub.Groups.AddToGroupAsync(player.ConnectionId!, room.Code);
    }

    private async Task DetachAsync(Room room, RoomPlayer player)
    {
        if (player.ConnectionId == null)
            return;
        await hub.Groups.RemoveFromGroupAsync(player.ConnectionId, room.Code);
        _userByConnection.TryRemove(player.ConnectionId, out _);
        player.ConnectionId = null;
    }

    private void Close(Room room)
    {
        room.Closed = true;
        room.AllAnswered?.TrySetResult();
        _rooms.TryRemove(room.Code, out _);
        foreach (var p in room.Players)
            _roomByUser.TryRemove(new KeyValuePair<int, string>(p.UserId, room.Code));
    }

    private static void CheckAllAnswered(Room room)
    {
        var active = room.Players.Where(p => p.Active).ToList();
        if (active.Count > 0 && active.All(p => room.Answers.ContainsKey(p.UserId)))
            room.AllAnswered?.TrySetResult();
    }

    private async Task LeaveCurrentRoomAsync(int userId)
    {
        if (_roomByUser.ContainsKey(userId))
            await LeaveAsync(userId);
    }

    private Room RoomOf(int userId) =>
        _roomByUser.TryGetValue(userId, out var code) && _rooms.TryGetValue(code, out var room)
            ? room
            : throw new HubException("You're not in a room.");

    private static void RequireHost(Room room, int userId)
    {
        if (room.HostUserId != userId)
            throw new HubException("Only the host can do that.");
    }

    private IClientProxy Group(Room room) => hub.Clients.Group(room.Code);

    private Task BroadcastRoomAsync(Room room) => Group(room).SendAsync(LiveEvents.RoomUpdated, ToDto(room));

    private RoomDto ToDto(Room room) => new(
        room.Code,
        room.State == RoomState.Lobby ? "lobby" : "playing",
        room.HostUserId,
        room.CategoryId,
        room.SportName,
        room.CategoryName,
        room.QuestionCount,
        (int)Math.Round(_options.SecondsPerQuestion),
        MaxPlayers,
        room.Players
            .Where(p => !p.Left)
            .OrderBy(p => p.JoinOrder)
            .Select(p => new RoomPlayerDto(p.UserId, p.DisplayName, p.Level, p.Connected))
            .ToList());

    private static LiveQuestionDto QuestionDto(Room room, TimeSpan timeLeft)
    {
        var q = room.Questions[room.QuestionIndex];
        return new LiveQuestionDto(room.QuestionIndex + 1, room.Questions.Count, q.Text, q.Options,
            Math.Max(0, Ms(timeLeft)));
    }

    private static PlayersAnsweredDto AnsweredDto(Room room)
    {
        var answered = room.Answers.Keys.ToList();
        var waiting = room.Players.Count(p => p.Active && !room.Answers.ContainsKey(p.UserId));
        return new PlayersAnsweredDto(room.QuestionIndex + 1, answered, waiting);
    }

    private static int Ms(TimeSpan time) => (int)time.TotalMilliseconds;

    private static string NewCode() =>
        string.Create(CodeLength, 0, (chars, _) =>
        {
            for (var i = 0; i < chars.Length; i++)
                chars[i] = CodeAlphabet[Random.Shared.Next(CodeAlphabet.Length)];
        });

    private record CategoryInfo(int Id, string Name, string SportName, int QuestionCount);

    private static void ApplyCategory(Room room, CategoryInfo category)
    {
        room.CategoryId = category.Id;
        room.CategoryName = category.Name;
        room.SportName = category.SportName;
        room.QuestionCount = Math.Min(category.QuestionCount, QuizService.MaxQuestionsPerQuiz);
    }

    private async Task<CategoryInfo> LoadCategoryAsync(int categoryId)
    {
        using var scope = scopes.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var category = await db.Categories
            .Where(c => c.Id == categoryId)
            .Select(c => new CategoryInfo(c.Id, c.Name, c.Sport.Name, c.Questions.Count))
            .SingleOrDefaultAsync();
        if (category == null)
            throw new HubException("Category not found.");
        if (category.QuestionCount == 0)
            throw new HubException("This category has no questions yet.");
        return category;
    }

    private async Task<RoomPlayer> LoadPlayerAsync(int userId, string connectionId, int joinOrder)
    {
        using var scope = scopes.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var name = await db.Users.Where(u => u.Id == userId).Select(u => u.DisplayName).SingleOrDefaultAsync()
            ?? throw new HubException("Please log in to continue.");
        var xp = await db.GameSessions.Where(g => g.UserId == userId).SumAsync(g => g.XpEarned);
        return new RoomPlayer
        {
            UserId = userId,
            DisplayName = name,
            Level = Levels.LevelFor(xp),
            JoinOrder = joinOrder,
            ConnectionId = connectionId,
        };
    }

    /// <summary>
    /// The same balanced, shuffled mix as a solo round. Nobody's recent rounds are avoided: with
    /// several players there's no one history to go by.
    /// </summary>
    private async Task<List<LiveQuestion>> LoadQuestionsAsync(int categoryId)
    {
        using var scope = scopes.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<AppDbContext>();
        var pool = await db.Questions
            .Where(q => q.CategoryId == categoryId)
            .Select(q => new QuizService.PoolQuestion(q.Id, q.Difficulty))
            .ToListAsync();
        var ids = QuizService.PickQuestions(pool, new HashSet<int>(), QuizService.MaxQuestionsPerQuiz, Random.Shared);
        var byId = await db.Questions.Where(q => ids.Contains(q.Id)).ToDictionaryAsync(q => q.Id);

        return ids.Select(id =>
        {
            var q = byId[id];
            string[] stored = [q.Option1, q.Option2, q.Option3, q.Option4];
            var order = QuizService.Shuffled([0, 1, 2, 3], Random.Shared);
            return new LiveQuestion(q.Id, q.Text, order.Select(i => stored[i]).ToArray(), Array.IndexOf(order, q.CorrectIndex));
        }).ToList();
    }
}

/// <summary>The names of the messages the server sends to players in a room.</summary>
public static class LiveEvents
{
    public const string RoomUpdated = "RoomUpdated";
    public const string GameStarting = "GameStarting";
    public const string QuestionStarted = "QuestionStarted";
    public const string PlayersAnswered = "PlayersAnswered";
    public const string QuestionEnded = "QuestionEnded";
    public const string GameOver = "GameOver";
    public const string RoomClosed = "RoomClosed";
    public const string Kicked = "Kicked";
}
