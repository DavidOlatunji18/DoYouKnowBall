import 'dart:async';

import 'package:flutter/foundation.dart';

import 'live_connection.dart';
import 'live_models.dart';

enum LivePhase {
  /// Not in a room.
  idle,

  /// Waiting in the room for the host to start.
  lobby,

  /// The host pressed Start; the first question is a few seconds away.
  starting,

  /// A question is open.
  question,

  /// Time's up: the answer, how the room picked, and the standings.
  reveal,

  /// The final podium.
  gameOver,

  /// Removed by the host, the room closed, or the connection was lost.
  ended,
}

/// One player's view of a live head-to-head game. Lives for the whole app so the
/// Challenge tab can create or join a room and the room screen can then show it.
/// Every change to the game comes from the server; this only turns those events
/// into what the screens draw.
class LiveGame extends ChangeNotifier {
  LiveGame({
    required LiveConnection Function() connect,
    required int? Function() myUserId,
    VoidCallback? onGameFinished,
    DateTime Function()? clock,
  }) : _connect = connect,
       _myUserId = myUserId,
       _onGameFinished = onGameFinished,
       _clock = clock ?? DateTime.now;

  final LiveConnection Function() _connect;
  final int? Function() _myUserId;
  final VoidCallback? _onGameFinished;
  final DateTime Function() _clock;

  LiveConnection? _connection;

  LivePhase _phase = LivePhase.idle;
  LiveRoom? _room;
  Duration _countdown = Duration.zero;
  LiveQuestion? _question;
  DateTime? _questionShownAt;
  int? _myPick;
  Duration? _myAnswerAfter;
  Set<int> _answered = {};
  QuestionResult? _result;
  GameOver? _gameOver;
  String? _endedMessage;
  String? _error;

  LivePhase get phase => _phase;
  LiveRoom? get room => _room;
  Duration get countdown => _countdown;
  LiveQuestion? get question => _question;
  int? get myPick => _myPick;

  /// How long this player took to lock in, measured on this device.
  Duration? get myAnswerAfter => _myAnswerAfter;
  Set<int> get answered => _answered;
  QuestionResult? get result => _result;
  GameOver? get gameOver => _gameOver;
  String? get endedMessage => _endedMessage;

  /// A failed action (e.g. a kick or start that the server refused).
  String? get error => _error;

  int? get myId => _myUserId();
  bool get inRoom => _phase != LivePhase.idle;
  bool get isHost => _room != null && _room!.hostUserId == myId;

  /// When the open question closes, on this device's clock.
  DateTime? get questionEndsAt =>
      _questionShownAt?.add(_question?.timeLimit ?? Duration.zero);

  /// Last question's standings, or none before the first one is scored.
  List<LiveStanding> get standings => _result?.standings ?? const [];

  Future<void> createRoom(int categoryId) => _enter('CreateRoom', [categoryId]);

  Future<void> joinRoom(String code) =>
      _enter('JoinRoom', [code.trim().toUpperCase()]);

  Future<void> changeCategory(int categoryId) async {
    final json = await _call('ChangeCategory', [categoryId]);
    if (json != null) _setRoom(json);
  }

  Future<void> kick(int userId) => _call('KickPlayer', [userId]);

  Future<void> start() => _call('StartGame');

  Future<void> answer(int index) async {
    final question = _question;
    if (_phase != LivePhase.question || question == null || _myPick != null) {
      return;
    }
    _myPick = index;
    _myAnswerAfter = _clock().difference(_questionShownAt ?? _clock());
    _answered = {..._answered, ?myId};
    notifyListeners();
    try {
      await _connection!.invoke('Answer', [question.number, index]);
    } on LiveError catch (e) {
      // Still on the same question? Let them pick again.
      if (_question == question) {
        _myPick = null;
        _myAnswerAfter = null;
      }
      _error = e.message;
      notifyListeners();
    }
  }

  /// After the podium, back to the room for a rematch.
  void backToLobby() {
    if (_phase != LivePhase.gameOver) return;
    _phase = _room == null ? LivePhase.idle : LivePhase.lobby;
    notifyListeners();
  }

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  /// Leaves the room (if still in one) and disconnects.
  Future<void> leave() async {
    final connection = _connection;
    final wasInRoom = _phase != LivePhase.ended && _phase != LivePhase.idle;
    _reset();
    notifyListeners();
    if (connection == null) return;
    try {
      if (wasInRoom) await connection.invoke('LeaveRoom');
    } on LiveError {
      // Disconnecting below frees the seat anyway.
    }
    await connection.stop();
  }

  Future<void> _enter(String method, List<Object> args) async {
    final connection = _connection ??= _open();
    try {
      await connection.start();
      final json = await connection.invoke(method, args);
      _resetGame();
      _endedMessage = null;
      _setRoom(json);
      _phase = _room!.playing ? LivePhase.starting : LivePhase.lobby;
      notifyListeners();
    } on LiveError {
      if (_phase == LivePhase.idle) {
        _connection = null;
        unawaited(connection.stop());
      }
      rethrow;
    }
  }

  Future<Object?> _call(String method, [List<Object> args = const []]) async {
    _error = null;
    try {
      return await _connection!.invoke(method, args);
    } on LiveError catch (e) {
      _error = e.message;
      notifyListeners();
      return null;
    }
  }

  LiveConnection _open() {
    final connection = _connect();
    connection.on('RoomUpdated', (json) {
      if (_phase == LivePhase.idle || _phase == LivePhase.ended) return;
      _setRoom(json);
      // Rejoined partway through a game: wait for the next question.
      if (_room!.playing && _phase == LivePhase.lobby) {
        _phase = LivePhase.starting;
      }
      notifyListeners();
    });
    connection.on('GameStarting', (json) {
      final map = json as Map;
      _resetGame();
      _countdown = Duration(milliseconds: map['countdownMs'] as int);
      _phase = LivePhase.starting;
      notifyListeners();
    });
    connection.on('QuestionStarted', (json) {
      _question = LiveQuestion.fromJson(_map(json));
      _questionShownAt = _clock();
      _myPick = null;
      _myAnswerAfter = null;
      _answered = {};
      _error = null;
      _phase = LivePhase.question;
      notifyListeners();
    });
    connection.on('PlayersAnswered', (json) {
      final update = PlayersAnswered.fromJson(_map(json));
      if (update.number != _question?.number) return;
      _answered = update.userIds;
      notifyListeners();
    });
    connection.on('QuestionEnded', (json) {
      _result = QuestionResult.fromJson(_map(json));
      _phase = LivePhase.reveal;
      notifyListeners();
    });
    connection.on('GameOver', (json) {
      _gameOver = GameOver.fromJson(_map(json));
      _phase = LivePhase.gameOver;
      _onGameFinished?.call();
      notifyListeners();
    });
    connection.on('RoomClosed', (message) => _end(message as String?));
    connection.on('Kicked', (message) => _end(message as String?));
    connection.onReconnected = _rejoin;
    connection.onClosed = () {
      if (_connection != connection) return;
      _connection = null;
      if (_phase != LivePhase.idle && _phase != LivePhase.ended) {
        _end("Lost the connection to the game.");
      }
    };
    return connection;
  }

  /// A new connection isn't in any room yet, so ask to be put back in this one.
  Future<void> _rejoin() async {
    final code = _room?.code;
    if (code == null || _phase == LivePhase.idle || _phase == LivePhase.ended) {
      return;
    }
    try {
      final json = await _connection!.invoke('JoinRoom', [code]);
      _setRoom(json);
      if (_phase == LivePhase.lobby && _room!.playing) {
        _phase = LivePhase.starting;
      }
      notifyListeners();
    } on LiveError catch (e) {
      _end(e.message);
    }
  }

  void _end(String? message) {
    _phase = LivePhase.ended;
    _endedMessage = message ?? 'This game has ended.';
    notifyListeners();
  }

  void _setRoom(Object? json) => _room = LiveRoom.fromJson(_map(json));

  void _resetGame() {
    _question = null;
    _questionShownAt = null;
    _myPick = null;
    _myAnswerAfter = null;
    _answered = {};
    _result = null;
    _gameOver = null;
    _error = null;
  }

  void _reset() {
    _resetGame();
    _connection = null;
    _room = null;
    _endedMessage = null;
    _phase = LivePhase.idle;
  }

  static Map<String, dynamic> _map(Object? json) =>
      Map<String, dynamic>.from(json as Map);

  @override
  void dispose() {
    unawaited(_connection?.stop());
    super.dispose();
  }
}
