namespace Dykb.Api.Dtos;

// Messages for live head-to-head games, sent over the game hub (/hubs/game).

public record RoomPlayerDto(int UserId, string DisplayName, int Level, bool Connected);

/// <summary>A room as everyone in it sees it. State is "lobby" or "playing".</summary>
public record RoomDto(string Code, string State, int HostUserId, int CategoryId, string SportName,
    string CategoryName, int QuestionCount, int SecondsPerQuestion, int MaxPlayers, List<RoomPlayerDto> Players);

/// <summary>Sent when the host starts: the first question follows after CountdownMs.</summary>
public record GameStartingDto(int CountdownMs, int QuestionCount);

/// <summary>A question, without its answer. TimeLimitMs is the time left to answer it.</summary>
public record LiveQuestionDto(int Number, int Total, string Text, string[] Options, int TimeLimitMs);

/// <summary>Who has locked in an answer to the current question, but not what they picked.</summary>
public record PlayersAnsweredDto(int Number, List<int> UserIds, int Waiting);

/// <summary>One player's line in the standings after a question. Gained is 0 for a wrong or missing answer.</summary>
public record LiveStandingDto(int Rank, int PreviousRank, int UserId, string DisplayName, int Points, int Gained,
    bool Correct, int? SelectedIndex);

/// <summary>Sent when time's up: the answer, how many picked each option, and the standings.</summary>
public record QuestionResultDto(int Number, int Total, int CorrectIndex, int[] Picks, List<LiveStandingDto> Standings,
    int NextInMs);

public record FinalStandingDto(int Rank, int UserId, string DisplayName, int Points, int Correct, int XpEarned);

/// <summary>Sent after the last question. The room then returns to its lobby for a rematch.</summary>
public record GameOverDto(int Total, List<FinalStandingDto> Standings);
