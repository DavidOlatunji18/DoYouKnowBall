import 'dart:io';

import 'package:dio/dio.dart';

/// A failed API call, with a message that's safe to show to the player.
class ApiError implements Exception {
  const ApiError(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  static const network =
      "Can't reach the server. Check your connection and try again.";
  static const unknown = 'Something went wrong. Please try again.';

  @override
  String toString() => 'ApiError($statusCode): $message';
}

class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.displayName,
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
    id: json['id'] as int,
    email: json['email'] as String,
    displayName: json['displayName'] as String,
  );

  final int id;
  final String email;
  final String displayName;

  Map<String, dynamic> toJson() => {
    'id': id,
    'email': email,
    'displayName': displayName,
  };
}

class AuthResult {
  const AuthResult({required this.token, required this.user});

  factory AuthResult.fromJson(Map<String, dynamic> json) => AuthResult(
    token: json['token'] as String,
    user: AppUser.fromJson(json['user'] as Map<String, dynamic>),
  );

  final String token;
  final AppUser user;
}

class Sport {
  const Sport({required this.id, required this.name});

  factory Sport.fromJson(Map<String, dynamic> json) =>
      Sport(id: json['id'] as int, name: json['name'] as String);

  final int id;
  final String name;
}

class SportCategory {
  const SportCategory({
    required this.id,
    required this.name,
    required this.sportId,
  });

  factory SportCategory.fromJson(Map<String, dynamic> json) => SportCategory(
    id: json['id'] as int,
    name: json['name'] as String,
    sportId: json['sportId'] as int,
  );

  final int id;
  final String name;
  final int sportId;
}

/// One finished round, as listed in the player's history.
class GameRecord {
  const GameRecord({
    required this.gameId,
    required this.sportName,
    required this.categoryName,
    required this.score,
    required this.total,
    required this.playedAt,
  });

  factory GameRecord.fromJson(Map<String, dynamic> json) => GameRecord(
    gameId: json['gameId'] as int,
    sportName: json['sportName'] as String,
    categoryName: json['categoryName'] as String,
    score: json['score'] as int,
    total: json['total'] as int,
    playedAt: DateTime.parse(json['playedAt'] as String).toLocal(),
  );

  final int gameId;
  final String sportName;
  final String categoryName;
  final int score;
  final int total;
  final DateTime playedAt;
}

/// A question as the API sends it: the text and four options, never the answer.
class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.text,
    required this.options,
  });

  factory QuizQuestion.fromJson(Map<String, dynamic> json) => QuizQuestion(
    id: json['id'] as int,
    text: json['text'] as String,
    options: (json['options'] as List<dynamic>).cast<String>(),
  );

  final int id;
  final String text;
  final List<String> options;
}

/// A round in progress. [sessionToken] ties each answer and the final
/// submission to this round on the server.
class Quiz {
  const Quiz({required this.sessionToken, required this.questions});

  factory Quiz.fromJson(Map<String, dynamic> json) => Quiz(
    sessionToken: json['sessionToken'] as String,
    questions: (json['questions'] as List<dynamic>)
        .map((j) => QuizQuestion.fromJson(j as Map<String, dynamic>))
        .toList(),
  );

  final String sessionToken;
  final List<QuizQuestion> questions;
}

/// The server's verdict on one answer, plus the running score.
class AnswerResult {
  const AnswerResult({
    required this.correct,
    required this.correctIndex,
    required this.score,
  });

  factory AnswerResult.fromJson(Map<String, dynamic> json) => AnswerResult(
    correct: json['correct'] as bool,
    correctIndex: json['correctIndex'] as int,
    score: json['score'] as int,
  );

  final bool correct;
  final int correctIndex;
  final int score;
}

/// One question in a finished round. [selectedIndex] is -1 if it was skipped.
class ReviewItem {
  const ReviewItem({
    required this.questionId,
    required this.correctIndex,
    required this.selectedIndex,
    required this.correct,
  });

  factory ReviewItem.fromJson(Map<String, dynamic> json) => ReviewItem(
    questionId: json['questionId'] as int,
    correctIndex: json['correctIndex'] as int,
    selectedIndex: json['selectedIndex'] as int,
    correct: json['correct'] as bool,
  );

  final int questionId;
  final int correctIndex;
  final int selectedIndex;
  final bool correct;
}

/// Where a round's XP came from: correct answers, finishing, and the perfect bonus.
class XpEarned {
  const XpEarned({
    required this.correct,
    required this.round,
    required this.perfect,
    required this.total,
  });

  factory XpEarned.fromJson(Map<String, dynamic> json) => XpEarned(
    correct: json['correct'] as int,
    round: json['round'] as int,
    perfect: json['perfect'] as int,
    total: json['total'] as int,
  );

  final int correct;
  final int round;
  final int perfect;
  final int total;
}

/// A player's XP, level and rank. [levelXp] is the XP gained since reaching
/// [level], out of [levelXpNeeded] for the next one.
class Progress {
  const Progress({
    required this.xp,
    required this.level,
    required this.levelXp,
    required this.levelXpNeeded,
    required this.rank,
  });

  factory Progress.fromJson(Map<String, dynamic> json) => Progress(
    xp: json['xp'] as int,
    level: json['level'] as int,
    levelXp: json['levelXp'] as int,
    levelXpNeeded: json['levelXpNeeded'] as int,
    rank: json['rank'] as String,
  );

  final int xp;
  final int level;
  final int levelXp;
  final int levelXpNeeded;

  /// The rank's name, e.g. "Real Fan".
  final String rank;

  double get fraction =>
      levelXpNeeded == 0 ? 0 : (levelXp / levelXpNeeded).clamp(0, 1);
}

/// A finished, saved round, scored by the server, with the XP it earned.
class GameResult {
  const GameResult({
    required this.gameId,
    required this.score,
    required this.total,
    required this.review,
    required this.xp,
    required this.before,
    required this.after,
  });

  factory GameResult.fromJson(Map<String, dynamic> json) => GameResult(
    gameId: json['gameId'] as int,
    score: json['score'] as int,
    total: json['total'] as int,
    review: (json['review'] as List<dynamic>)
        .map((j) => ReviewItem.fromJson(j as Map<String, dynamic>))
        .toList(),
    xp: XpEarned.fromJson(json['xp'] as Map<String, dynamic>),
    before: Progress.fromJson(json['before'] as Map<String, dynamic>),
    after: Progress.fromJson(json['after'] as Map<String, dynamic>),
  );

  final int gameId;
  final int score;
  final int total;
  final List<ReviewItem> review;
  final XpEarned xp;

  /// The player's progress before and after this round.
  final Progress before;
  final Progress after;
}

/// One player on a leaderboard. [xp] is what they earned on this board (all
/// sports, or one); [level] and [rankName] are their overall progress.
/// [bestScore] is only set on sport boards.
class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.displayName,
    required this.xp,
    required this.level,
    required this.rankName,
    required this.bestScore,
    required this.gamesPlayed,
  });

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) =>
      LeaderboardEntry(
        rank: json['rank'] as int,
        displayName: json['displayName'] as String,
        xp: json['xp'] as int,
        level: json['level'] as int,
        rankName: json['rankName'] as String,
        bestScore: json['bestScore'] as int?,
        gamesPlayed: json['gamesPlayed'] as int,
      );

  /// Position on the board; tied players share it.
  final int rank;
  final String displayName;
  final int xp;
  final int level;
  final String rankName;
  final int? bestScore;
  final int gamesPlayed;
}

/// The top players, plus the caller's own row ([me] is null if they haven't
/// played on this board yet).
class Leaderboard {
  const Leaderboard({required this.top, required this.me});

  factory Leaderboard.fromJson(Map<String, dynamic> json) => Leaderboard(
    top: (json['top'] as List<dynamic>)
        .map((j) => LeaderboardEntry.fromJson(j as Map<String, dynamic>))
        .toList(),
    me: json['me'] == null
        ? null
        : LeaderboardEntry.fromJson(json['me'] as Map<String, dynamic>),
  );

  final List<LeaderboardEntry> top;
  final LeaderboardEntry? me;
}

/// Talks to the Do You Know Ball? API. Attaches the saved JWT to every request
/// and calls [onUnauthorized] when the server rejects it (expired or revoked),
/// so the app can send the player back to log in.
///
/// Requests that are safe to send twice (reads, and logging in) are retried after
/// [retryDelays] when the connection fails or the server errors. Azure briefly takes
/// the database offline for maintenance, and a retry turns that into a slow load
/// instead of an error.
class ApiClient {
  ApiClient({
    required String baseUrl,
    required String? Function() token,
    void Function()? onUnauthorized,
    Dio? dio,
    this.retryDelays = defaultRetryDelays,
  }) : _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = baseUrl
      ..connectTimeout = const Duration(seconds: 10)
      ..receiveTimeout = const Duration(seconds: 15)
      ..contentType = Headers.jsonContentType;

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final jwt = token();
          if (jwt != null) options.headers['Authorization'] = 'Bearer $jwt';
          handler.next(options);
        },
        onError: (error, handler) async {
          // A 401 from /auth/* just means bad credentials; anywhere else the session is no good.
          final isAuthCall = error.requestOptions.path.startsWith('/auth/');
          if (error.response?.statusCode == 401 && !isAuthCall) {
            onUnauthorized?.call();
          }

          final options = error.requestOptions;
          final attempt = options.extra[_attemptKey] as int? ?? 0;
          if (attempt < retryDelays.length &&
              _isSafeToRepeat(options) &&
              _isTransient(error)) {
            await Future<void>.delayed(retryDelays[attempt]);
            options.extra[_attemptKey] = attempt + 1;
            try {
              // Goes through these interceptors again, so a further failure retries
              // with the next delay before it lands here.
              return handler.resolve(await _dio.fetch<dynamic>(options));
            } on DioException catch (e) {
              return handler.next(e);
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  final Dio _dio;

  /// How long to wait before each retry; one retry per entry.
  final List<Duration> retryDelays;

  static const defaultRetryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 5),
  ];

  static const _attemptKey = 'retryAttempt';

  /// Reads change nothing, and logging in twice is harmless. Other writes are never
  /// repeated: if the first one reached the server, a second could count an answer
  /// twice or be refused as a duplicate.
  static bool _isSafeToRepeat(RequestOptions options) =>
      options.method == 'GET' || options.path == '/auth/login';

  /// No answer at all, or the server failing while it waits for the database.
  static bool _isTransient(DioException e) {
    const connectionTypes = {
      DioExceptionType.connectionError,
      DioExceptionType.connectionTimeout,
      DioExceptionType.receiveTimeout,
    };
    final status = e.response?.statusCode;
    return connectionTypes.contains(e.type) ||
        e.error is SocketException ||
        (status != null && status >= 500);
  }

  Future<AuthResult> register({
    required String email,
    required String password,
    required String displayName,
  }) => _post('/auth/register', {
    'email': email,
    'password': password,
    'displayName': displayName,
  }, AuthResult.fromJson);

  /// [emailOrUsername] accepts either; the API works out which it is.
  Future<AuthResult> login({
    required String emailOrUsername,
    required String password,
  }) => _post('/auth/login', {
    'emailOrUsername': emailOrUsername,
    'password': password,
  }, AuthResult.fromJson);

  /// The account behind the saved token; a 401 means the login is no longer valid.
  Future<AppUser> me() async =>
      AppUser.fromJson(await _get<Map<String, dynamic>>('/me'));

  Future<List<Sport>> sports() async => (await _get<List<dynamic>>(
    '/sports',
  )).map((j) => Sport.fromJson(j as Map<String, dynamic>)).toList();

  Future<List<SportCategory>> categories(int sportId) async =>
      (await _get<List<dynamic>>(
        '/sports/$sportId/categories',
      )).map((j) => SportCategory.fromJson(j as Map<String, dynamic>)).toList();

  /// The player's most recent rounds, newest first (the API returns up to 50).
  Future<List<GameRecord>> history() async => (await _get<List<dynamic>>(
    '/games/history',
  )).map((j) => GameRecord.fromJson(j as Map<String, dynamic>)).toList();

  /// Starts a round: up to 10 random questions from the category.
  Future<Quiz> quiz(int categoryId) async => Quiz.fromJson(
    await _get<Map<String, dynamic>>('/quiz?categoryId=$categoryId'),
  );

  /// Locks in one answer and returns whether it was right.
  Future<AnswerResult> answer({
    required String sessionToken,
    required int questionId,
    required int selectedIndex,
  }) => _post('/quiz/answer', {
    'sessionToken': sessionToken,
    'questionId': questionId,
    'selectedIndex': selectedIndex,
  }, AnswerResult.fromJson);

  /// Finishes the round; the server scores it from the locked-in answers.
  Future<GameResult> submitGame(String sessionToken) =>
      _post('/games', {'sessionToken': sessionToken}, GameResult.fromJson);

  /// The top 10 players by XP: across all sports, or in one when [sportId] is given.
  Future<Leaderboard> leaderboard({int? sportId}) async => Leaderboard.fromJson(
    await _get<Map<String, dynamic>>(
      sportId == null ? '/leaderboard' : '/leaderboard?sportId=$sportId',
    ),
  );

  /// The logged-in player's XP, level and rank.
  Future<Progress> progress() async =>
      Progress.fromJson(await _get<Map<String, dynamic>>('/me/progress'));

  Future<T> _get<T>(String path) async {
    try {
      final response = await _dio.get<T>(path);
      return response.data as T;
    } on DioException catch (e) {
      throw _toApiError(e);
    }
  }

  Future<T> _post<T>(
    String path,
    Object body,
    T Function(Map<String, dynamic>) parse,
  ) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(path, data: body);
      return parse(response.data!);
    } on DioException catch (e) {
      throw _toApiError(e);
    }
  }

  static ApiError _toApiError(DioException e) {
    const networkTypes = {
      DioExceptionType.connectionError,
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
    };
    if (networkTypes.contains(e.type) || e.error is SocketException) {
      return const ApiError(ApiError.network);
    }

    final data = e.response?.data;
    final message = data is Map && data['error'] is String
        ? data['error'] as String
        : ApiError.unknown;
    return ApiError(message, statusCode: e.response?.statusCode);
  }
}
