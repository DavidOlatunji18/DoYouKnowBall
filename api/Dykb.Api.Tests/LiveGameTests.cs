using System.Threading.Channels;
using Dykb.Api.Dtos;
using Dykb.Api.Live;
using Microsoft.AspNetCore.SignalR;
using Microsoft.AspNetCore.SignalR.Client;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;

namespace Dykb.Api.Tests;

public class LiveGameTests : IDisposable
{
    private readonly ApiFactory _factory = new();

    public void Dispose() => _factory.Dispose();

    [Fact]
    public async Task FullGame_EveryoneGetsTheSameQuestions_AndResultsAreSavedLikeSoloRounds()
    {
        var category = await _factory.SeedCategoryAsync("NFL", "Players", questionCount: 12);
        await using var host = await LivePlayer.ConnectAsync(_factory, "host_player");
        await using var guest = await LivePlayer.ConnectAsync(_factory, "guest_player");

        var room = await host.CreateRoomAsync(category.Id);
        Assert.Equal(RoomManager.CodeLength, room.Code.Length);
        Assert.Equal("lobby", room.State);
        Assert.Equal(host.UserId, room.HostUserId);

        // Codes aren't case sensitive.
        var joined = await guest.JoinRoomAsync(room.Code.ToLowerInvariant());
        Assert.Equal(["host_player", "guest_player"], joined.Players.Select(p => p.DisplayName));
        await host.NextAsync<RoomDto>(LiveEvents.RoomUpdated, r => r.Players.Count == 2);

        await host.StartGameAsync();
        Assert.Equal(10, (await guest.NextAsync<GameStartingDto>(LiveEvents.GameStarting)).QuestionCount);

        // Questions last 30 seconds here, so this only finishes in time because each one ends as
        // soon as both players have answered.
        for (var n = 1; n <= 10; n++)
        {
            var question = await host.NextAsync<LiveQuestionDto>(LiveEvents.QuestionStarted);
            var guestsQuestion = await guest.NextAsync<LiveQuestionDto>(LiveEvents.QuestionStarted);
            Assert.Equal(n, question.Number);
            Assert.Equal(question.Text, guestsQuestion.Text);
            Assert.Equal(question.Options, guestsQuestion.Options);

            var right = CorrectIndexOf(question);
            await host.AnswerAsync(n, right);
            await guest.AnswerAsync(n, (right + 1) % 4);

            var result = await guest.NextAsync<QuestionResultDto>(LiveEvents.QuestionEnded);
            await host.NextAsync<QuestionResultDto>(LiveEvents.QuestionEnded);
            Assert.Equal(right, result.CorrectIndex);
            Assert.Equal(1, result.Picks[right]);
            var hostLine = result.Standings.Single(s => s.UserId == host.UserId);
            var guestLine = result.Standings.Single(s => s.UserId == guest.UserId);
            Assert.True(hostLine.Correct);
            Assert.InRange(hostLine.Gained, RoomManager.CorrectPoints, RoomManager.CorrectPoints + RoomManager.SpeedBonus);
            Assert.Equal((1, 2), (hostLine.Rank, guestLine.Rank));
            Assert.False(guestLine.Correct);
            Assert.Equal(0, guestLine.Gained);
        }

        var over = await guest.NextAsync<GameOverDto>(LiveEvents.GameOver);
        Assert.Equal([host.UserId, guest.UserId], over.Standings.Select(s => s.UserId));
        Assert.Equal((10, 150), (over.Standings[0].Correct, over.Standings[0].XpEarned));
        Assert.Equal((0, 20), (over.Standings[1].Correct, over.Standings[1].XpEarned));

        var saved = await _factory.WithDbAsync(db => db.GameSessions.OrderByDescending(g => g.Score).ToListAsync());
        Assert.Equal([10, 0], saved.Select(g => g.Score));
        Assert.All(saved, g => Assert.Equal((category.Id, 10), (g.CategoryId, g.Total)));

        // The room goes back to its lobby, ready for a rematch.
        var lobby = await host.NextAsync<RoomDto>(LiveEvents.RoomUpdated, r => r.State == "lobby");
        Assert.Equal(2, lobby.Players.Count);
    }

    [Fact]
    public async Task Question_EndsWhenTimeRunsOut_AndLateAnswersAreRefused()
    {
        using var factory = new ApiFactory(secondsPerQuestion: 0.3);
        var category = await factory.SeedCategoryAsync();
        await using var host = await LivePlayer.ConnectAsync(factory);
        await using var guest = await LivePlayer.ConnectAsync(factory);
        var room = await host.CreateRoomAsync(category.Id);
        await guest.JoinRoomAsync(room.Code);
        await host.StartGameAsync();

        await host.NextAsync<LiveQuestionDto>(LiveEvents.QuestionStarted);
        var result = await host.NextAsync<QuestionResultDto>(LiveEvents.QuestionEnded);

        Assert.Equal([0, 0, 0, 0], result.Picks);
        Assert.All(result.Standings, s => Assert.Equal((0, 1, null), (s.Gained, s.Rank, s.SelectedIndex)));
        Assert.Equal("Time's up for that question.", await ErrorOf(() => host.AnswerAsync(1, 0)));
    }

    [Fact]
    public async Task Answer_CanOnlyBeLockedInOnce()
    {
        var category = await _factory.SeedCategoryAsync();
        await using var host = await LivePlayer.ConnectAsync(_factory);
        await using var guest = await LivePlayer.ConnectAsync(_factory);
        var room = await host.CreateRoomAsync(category.Id);
        await guest.JoinRoomAsync(room.Code);
        await host.StartGameAsync();
        await host.NextAsync<LiveQuestionDto>(LiveEvents.QuestionStarted);

        await host.AnswerAsync(1, 0);
        var answered = await guest.NextAsync<PlayersAnsweredDto>(LiveEvents.PlayersAnswered);

        Assert.Equal([host.UserId], answered.UserIds);
        Assert.Equal(1, answered.Waiting);
        Assert.Equal("You've already locked in an answer.", await ErrorOf(() => host.AnswerAsync(1, 1)));
    }

    [Fact]
    public async Task Join_UnknownCode_IsRefused()
    {
        await using var player = await LivePlayer.ConnectAsync(_factory);

        Assert.Equal("No room with that code. Check it and try again.", await ErrorOf(() => player.JoinRoomAsync("ZZZZZZ")));
    }

    [Fact]
    public async Task Start_NeedsTheHost_AndTwoPlayers()
    {
        var category = await _factory.SeedCategoryAsync();
        await using var host = await LivePlayer.ConnectAsync(_factory);
        await using var guest = await LivePlayer.ConnectAsync(_factory);
        var room = await host.CreateRoomAsync(category.Id);

        Assert.Equal("You need at least 2 players to start.", await ErrorOf(host.StartGameAsync));

        await guest.JoinRoomAsync(room.Code);
        Assert.Equal("Only the host can do that.", await ErrorOf(guest.StartGameAsync));
        Assert.Equal("Only the host can do that.", await ErrorOf(() => guest.ChangeCategoryAsync(category.Id)));
    }

    [Fact]
    public async Task Join_RoomHoldsEightPlayers()
    {
        var category = await _factory.SeedCategoryAsync();
        var players = new List<LivePlayer>();
        try
        {
            for (var i = 0; i < RoomManager.MaxPlayers + 1; i++)
                players.Add(await LivePlayer.ConnectAsync(_factory));
            var room = await players[0].CreateRoomAsync(category.Id);
            foreach (var p in players.Skip(1).Take(RoomManager.MaxPlayers - 1))
                await p.JoinRoomAsync(room.Code);

            Assert.Equal("That room is full.", await ErrorOf(() => players[^1].JoinRoomAsync(room.Code)));
        }
        finally
        {
            foreach (var p in players)
                await p.DisposeAsync();
        }
    }

    [Fact]
    public async Task Join_AfterTheGameStarts_IsRefused()
    {
        var category = await _factory.SeedCategoryAsync();
        await using var host = await LivePlayer.ConnectAsync(_factory);
        await using var guest = await LivePlayer.ConnectAsync(_factory);
        await using var late = await LivePlayer.ConnectAsync(_factory);
        var room = await host.CreateRoomAsync(category.Id);
        await guest.JoinRoomAsync(room.Code);
        await host.StartGameAsync();

        Assert.Equal("That game has already started.", await ErrorOf(() => late.JoinRoomAsync(room.Code)));
    }

    [Fact]
    public async Task HostLeavingTheLobby_PassesHostOn_AndAnEmptyRoomCloses()
    {
        var category = await _factory.SeedCategoryAsync();
        var rooms = _factory.Services.GetRequiredService<RoomManager>();
        await using var host = await LivePlayer.ConnectAsync(_factory);
        await using var guest = await LivePlayer.ConnectAsync(_factory);
        var room = await host.CreateRoomAsync(category.Id);
        await guest.JoinRoomAsync(room.Code);

        await host.LeaveRoomAsync();
        var updated = await guest.NextAsync<RoomDto>(LiveEvents.RoomUpdated, r => r.Players.Count == 1);
        Assert.Equal(guest.UserId, updated.HostUserId);

        await guest.LeaveRoomAsync();
        Assert.Equal(0, rooms.RoomCount);
    }

    [Fact]
    public async Task Kick_RemovesThePlayer_WhoCantComeBack()
    {
        var category = await _factory.SeedCategoryAsync();
        await using var host = await LivePlayer.ConnectAsync(_factory);
        await using var guest = await LivePlayer.ConnectAsync(_factory);
        await using var stranger = await LivePlayer.ConnectAsync(_factory);
        var room = await host.CreateRoomAsync(category.Id);
        await guest.JoinRoomAsync(room.Code);
        await stranger.JoinRoomAsync(room.Code);

        await host.KickAsync(stranger.UserId);

        Assert.Equal("The host removed you from the room.", await stranger.NextAsync<string>(LiveEvents.Kicked));
        var updated = await guest.NextAsync<RoomDto>(LiveEvents.RoomUpdated,
            r => r.Players.All(p => p.UserId != stranger.UserId));
        Assert.Equal(2, updated.Players.Count);
        Assert.Equal("The host removed you from this room.", await ErrorOf(() => stranger.JoinRoomAsync(room.Code)));
    }

    [Fact]
    public async Task Kick_OnlyTheHost_OnlyOthers_OnlyInTheLobby()
    {
        var category = await _factory.SeedCategoryAsync();
        await using var host = await LivePlayer.ConnectAsync(_factory);
        await using var guest = await LivePlayer.ConnectAsync(_factory);
        var room = await host.CreateRoomAsync(category.Id);
        await guest.JoinRoomAsync(room.Code);

        Assert.Equal("Only the host can do that.", await ErrorOf(() => guest.KickAsync(host.UserId)));
        Assert.Equal("You can't remove yourself. Leave the room instead.", await ErrorOf(() => host.KickAsync(host.UserId)));

        await host.StartGameAsync();
        Assert.Equal("You can only remove players before the game starts.", await ErrorOf(() => host.KickAsync(guest.UserId)));
    }

    [Fact]
    public async Task DroppingOutMidGame_KeepsTheSeat_AndThePlayerCanRejoin()
    {
        var category = await _factory.SeedCategoryAsync(questionCount: 12);
        var guestAuth = await _factory.RegisterAsync();
        await using var host = await LivePlayer.ConnectAsync(_factory);
        var guest = await LivePlayer.ConnectAsAsync(_factory, guestAuth);
        var room = await host.CreateRoomAsync(category.Id);
        await guest.JoinRoomAsync(room.Code);
        await host.StartGameAsync();
        await host.NextAsync<LiveQuestionDto>(LiveEvents.QuestionStarted);

        await guest.DisposeAsync();
        var dropped = await host.NextAsync<RoomDto>(LiveEvents.RoomUpdated,
            r => r.Players.Any(p => p.UserId == guestAuth.User.Id && !p.Connected));
        Assert.Equal(2, dropped.Players.Count);

        // With the guest gone, the host's answer is the last one needed, so the game moves on.
        await host.AnswerAsync(1, 0);
        await host.NextAsync<QuestionResultDto>(LiveEvents.QuestionEnded);
        var second = await host.NextAsync<LiveQuestionDto>(LiveEvents.QuestionStarted);

        await using var back = await LivePlayer.ConnectAsAsync(_factory, guestAuth);
        var rejoined = await back.JoinRoomAsync(room.Code);
        Assert.Equal("playing", rejoined.State);
        Assert.True(rejoined.Players.Single(p => p.UserId == guestAuth.User.Id).Connected);
        var caughtUp = await back.NextAsync<LiveQuestionDto>(LiveEvents.QuestionStarted);
        Assert.Equal((second.Number, second.Text), (caughtUp.Number, caughtUp.Text));
    }

    [Fact]
    public async Task Hub_RequiresALogin()
    {
        await using var connection = _factory.CreateHubConnection(token: null);

        await Assert.ThrowsAsync<HttpRequestException>(() => connection.StartAsync());
    }

    [Theory]
    [InlineData(false, 0, 0)]
    [InlineData(true, 0, 100)]
    [InlineData(true, 7.5, 75)]
    [InlineData(true, 15, 50)]
    [InlineData(true, 20, 50)]
    public void PointsFor_RewardsRightAnswers_MoreForSpeed(bool correct, double seconds, int expected) =>
        Assert.Equal(expected, RoomManager.PointsFor(correct, TimeSpan.FromSeconds(seconds), TimeSpan.FromSeconds(15)));

    [Fact]
    public void Rank_TiedPlayersShareAPlace()
    {
        var players = new[] { 300, 250, 250, 100 }
            .Select((points, i) => new RoomPlayer { UserId = i, DisplayName = $"p{i}", JoinOrder = i, Points = points })
            .ToList();

        RoomManager.Rank(players);

        Assert.Equal([1, 2, 2, 4], players.Select(p => p.Rank));
    }

    /// <summary>Seeded questions have options A to D, and question i's answer is "ABCD"[i % 4].</summary>
    private static int CorrectIndexOf(LiveQuestionDto question)
    {
        var i = int.Parse(question.Text.Split(' ')[^1]);
        return Array.IndexOf(question.Options, "ABCD"[i % 4].ToString());
    }

    /// <summary>The message a refused hub call shows the player.</summary>
    private static async Task<string> ErrorOf(Func<Task> call)
    {
        var error = await Assert.ThrowsAsync<HubException>(call);
        const string marker = "HubException: ";
        var at = error.Message.IndexOf(marker, StringComparison.Ordinal);
        return at < 0 ? error.Message : error.Message[(at + marker.Length)..];
    }
}

/// <summary>One test player on the live game hub, keeping every message the server sends them.</summary>
internal sealed class LivePlayer : IAsyncDisposable
{
    private static readonly TimeSpan WaitLimit = TimeSpan.FromSeconds(10);
    private readonly Dictionary<string, Channel<object>> _inbox = [];

    private LivePlayer(HubConnection connection, int userId)
    {
        Connection = connection;
        UserId = userId;
        Listen<RoomDto>(LiveEvents.RoomUpdated);
        Listen<GameStartingDto>(LiveEvents.GameStarting);
        Listen<LiveQuestionDto>(LiveEvents.QuestionStarted);
        Listen<PlayersAnsweredDto>(LiveEvents.PlayersAnswered);
        Listen<QuestionResultDto>(LiveEvents.QuestionEnded);
        Listen<GameOverDto>(LiveEvents.GameOver);
        Listen<string>(LiveEvents.RoomClosed);
        Listen<string>(LiveEvents.Kicked);
    }

    public HubConnection Connection { get; }
    public int UserId { get; }

    public static async Task<LivePlayer> ConnectAsync(ApiFactory factory, string? displayName = null) =>
        await ConnectAsAsync(factory, await factory.RegisterAsync(displayName: displayName));

    public static async Task<LivePlayer> ConnectAsAsync(ApiFactory factory, AuthResponse auth)
    {
        var player = new LivePlayer(factory.CreateHubConnection(auth.Token), auth.User.Id);
        await player.Connection.StartAsync();
        return player;
    }

    public Task<RoomDto> CreateRoomAsync(int categoryId) => Connection.InvokeAsync<RoomDto>("CreateRoom", categoryId);
    public Task<RoomDto> JoinRoomAsync(string code) => Connection.InvokeAsync<RoomDto>("JoinRoom", code);
    public Task<RoomDto> ChangeCategoryAsync(int categoryId) => Connection.InvokeAsync<RoomDto>("ChangeCategory", categoryId);
    public Task KickAsync(int userId) => Connection.InvokeAsync("KickPlayer", userId);
    public Task StartGameAsync() => Connection.InvokeAsync("StartGame");
    public Task AnswerAsync(int number, int selectedIndex) => Connection.InvokeAsync("Answer", number, selectedIndex);
    public Task LeaveRoomAsync() => Connection.InvokeAsync("LeaveRoom");

    /// <summary>The next <paramref name="eventName"/> message, failing the test if none comes in time.</summary>
    public async Task<T> NextAsync<T>(string eventName)
    {
        using var timeout = new CancellationTokenSource(WaitLimit);
        return (T)await _inbox[eventName].Reader.ReadAsync(timeout.Token);
    }

    /// <summary>The next <paramref name="eventName"/> message that matches, skipping earlier ones.</summary>
    public async Task<T> NextAsync<T>(string eventName, Func<T, bool> match)
    {
        while (true)
        {
            var message = await NextAsync<T>(eventName);
            if (match(message))
                return message;
        }
    }

    private void Listen<T>(string eventName)
    {
        var channel = Channel.CreateUnbounded<object>();
        _inbox[eventName] = channel;
        Connection.On<T>(eventName, message => channel.Writer.TryWrite(message!));
    }

    public ValueTask DisposeAsync() => Connection.DisposeAsync();
}
