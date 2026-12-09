/// What the game server sends during a live head-to-head game. These mirror the
/// API's LiveDtos.cs, which arrive as camelCase JSON.
library;

typedef Json = Map<String, dynamic>;

List<T> _list<T>(Object? value, T Function(Json) parse) => (value as List)
    .map((j) => parse(Map<String, dynamic>.from(j as Map)))
    .toList();

class RoomPlayer {
  const RoomPlayer({
    required this.userId,
    required this.displayName,
    required this.level,
    required this.connected,
  });

  factory RoomPlayer.fromJson(Json json) => RoomPlayer(
    userId: json['userId'] as int,
    displayName: json['displayName'] as String,
    level: json['level'] as int,
    connected: json['connected'] as bool? ?? true,
  );

  final int userId;
  final String displayName;
  final int level;
  final bool connected;
}

class LiveRoom {
  const LiveRoom({
    required this.code,
    required this.playing,
    required this.hostUserId,
    required this.categoryId,
    required this.sportName,
    required this.categoryName,
    required this.questionCount,
    required this.secondsPerQuestion,
    required this.maxPlayers,
    required this.players,
  });

  factory LiveRoom.fromJson(Json json) => LiveRoom(
    code: json['code'] as String,
    playing: json['state'] == 'playing',
    hostUserId: json['hostUserId'] as int,
    categoryId: json['categoryId'] as int,
    sportName: json['sportName'] as String,
    categoryName: json['categoryName'] as String,
    questionCount: json['questionCount'] as int,
    secondsPerQuestion: json['secondsPerQuestion'] as int,
    maxPlayers: json['maxPlayers'] as int,
    players: _list(json['players'], RoomPlayer.fromJson),
  );

  final String code;
  final bool playing;
  final int hostUserId;
  final int categoryId;
  final String sportName;
  final String categoryName;
  final int questionCount;
  final int secondsPerQuestion;
  final int maxPlayers;
  final List<RoomPlayer> players;

  static const minPlayers = 2;

  bool get canStart => players.length >= minPlayers;
}

class LiveQuestion {
  const LiveQuestion({
    required this.number,
    required this.total,
    required this.text,
    required this.options,
    required this.timeLimit,
  });

  factory LiveQuestion.fromJson(Json json) => LiveQuestion(
    number: json['number'] as int,
    total: json['total'] as int,
    text: json['text'] as String,
    options: (json['options'] as List).cast<String>(),
    timeLimit: Duration(milliseconds: json['timeLimitMs'] as int),
  );

  final int number;
  final int total;
  final String text;
  final List<String> options;

  /// Time left when this question reached the player. Less than the full 15
  /// seconds if they rejoined partway through.
  final Duration timeLimit;
}

class PlayersAnswered {
  const PlayersAnswered({
    required this.number,
    required this.userIds,
    required this.waiting,
  });

  factory PlayersAnswered.fromJson(Json json) => PlayersAnswered(
    number: json['number'] as int,
    userIds: (json['userIds'] as List).cast<int>().toSet(),
    waiting: json['waiting'] as int,
  );

  final int number;
  final Set<int> userIds;
  final int waiting;
}

class LiveStanding {
  const LiveStanding({
    required this.rank,
    required this.previousRank,
    required this.userId,
    required this.displayName,
    required this.points,
    required this.gained,
    required this.correct,
    required this.selectedIndex,
  });

  factory LiveStanding.fromJson(Json json) => LiveStanding(
    rank: json['rank'] as int,
    previousRank: json['previousRank'] as int,
    userId: json['userId'] as int,
    displayName: json['displayName'] as String,
    points: json['points'] as int,
    gained: json['gained'] as int,
    correct: json['correct'] as bool,
    selectedIndex: json['selectedIndex'] as int?,
  );

  final int rank;

  /// 0 before the first question has been scored.
  final int previousRank;
  final int userId;
  final String displayName;
  final int points;
  final int gained;
  final bool correct;
  final int? selectedIndex;

  /// Places climbed since the last question: positive is up.
  int get movement => previousRank == 0 ? 0 : previousRank - rank;
}

class QuestionResult {
  const QuestionResult({
    required this.number,
    required this.total,
    required this.correctIndex,
    required this.picks,
    required this.standings,
    required this.nextIn,
  });

  factory QuestionResult.fromJson(Json json) => QuestionResult(
    number: json['number'] as int,
    total: json['total'] as int,
    correctIndex: json['correctIndex'] as int,
    picks: (json['picks'] as List).cast<int>(),
    standings: _list(json['standings'], LiveStanding.fromJson),
    nextIn: Duration(milliseconds: json['nextInMs'] as int),
  );

  final int number;
  final int total;
  final int correctIndex;

  /// How many players picked each of the four answers.
  final List<int> picks;
  final List<LiveStanding> standings;
  final Duration nextIn;

  bool get isLast => number >= total;
}

class FinalStanding {
  const FinalStanding({
    required this.rank,
    required this.userId,
    required this.displayName,
    required this.points,
    required this.correct,
    required this.xpEarned,
  });

  factory FinalStanding.fromJson(Json json) => FinalStanding(
    rank: json['rank'] as int,
    userId: json['userId'] as int,
    displayName: json['displayName'] as String,
    points: json['points'] as int,
    correct: json['correct'] as int,
    xpEarned: json['xpEarned'] as int,
  );

  final int rank;
  final int userId;
  final String displayName;
  final int points;
  final int correct;
  final int xpEarned;
}

class GameOver {
  const GameOver({required this.total, required this.standings});

  factory GameOver.fromJson(Json json) => GameOver(
    total: json['total'] as int,
    standings: _list(json['standings'], FinalStanding.fromJson),
  );

  final int total;
  final List<FinalStanding> standings;
}
