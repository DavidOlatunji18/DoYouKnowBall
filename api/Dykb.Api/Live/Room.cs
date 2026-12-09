namespace Dykb.Api.Live;

public enum RoomState { Lobby, Playing }

public class RoomPlayer
{
    public required int UserId { get; init; }
    public required string DisplayName { get; init; }
    public required int JoinOrder { get; init; }
    public int Level { get; set; }

    /// <summary>The player's live connection; null while they're disconnected.</summary>
    public string? ConnectionId { get; set; }
    public bool Connected => ConnectionId != null;

    /// <summary>Left a game in progress: they keep no seat and the game isn't saved for them.</summary>
    public bool Left { get; set; }

    // This game's score.
    public int Points { get; set; }
    public int CorrectCount { get; set; }
    public int Rank { get; set; } = 1;

    public bool InGame => !Left;
    public bool Active => Connected && !Left;
}

/// <summary>A question as served in a game: options already shuffled, CorrectIndex in that order.</summary>
public record LiveQuestion(int Id, string Text, string[] Options, int CorrectIndex);

public record LiveAnswer(int SelectedIndex, TimeSpan Elapsed);

/// <summary>
/// One room and the game running in it. Everything here is guarded by <see cref="Gate"/>:
/// hub calls and the game loop take it before reading or changing anything.
/// </summary>
public class Room
{
    public required string Code { get; init; }
    public SemaphoreSlim Gate { get; } = new(1, 1);

    public RoomState State { get; set; } = RoomState.Lobby;
    public int HostUserId { get; set; }
    public int CategoryId { get; set; }
    public string SportName { get; set; } = "";
    public string CategoryName { get; set; } = "";
    public int QuestionCount { get; set; }
    public List<RoomPlayer> Players { get; } = [];
    public int NextJoinOrder { get; set; }

    /// <summary>Players the host removed; they can't come back to this room.</summary>
    public HashSet<int> Kicked { get; } = [];

    // The game in progress.
    public List<LiveQuestion> Questions { get; set; } = [];
    public int QuestionIndex { get; set; } = -1;
    public bool QuestionOpen { get; set; }
    public DateTime QuestionStartedAt { get; set; }
    public Dictionary<int, LiveAnswer> Answers { get; } = [];
    public TaskCompletionSource? AllAnswered { get; set; }

    /// <summary>Set once the room is gone, so a game loop still running stops.</summary>
    public bool Closed { get; set; }

    public RoomPlayer? Find(int userId) => Players.Find(p => p.UserId == userId);
}
