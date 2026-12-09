import 'package:dykb/live/live_connection.dart';
import 'package:dykb/live/live_game.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:signalr_netcore/errors.dart';

import 'support/fakes.dart';
import 'support/live_json.dart';

void main() {
  late FakeLiveConnection server;
  late LiveGame game;
  late int finished;

  setUp(() {
    server = FakeLiveConnection();
    finished = 0;
    game = LiveGame(
      connect: () => server,
      myUserId: () => 1,
      onGameFinished: () => finished++,
    );
  });

  tearDown(() => game.dispose());

  test('creating a room connects and opens the lobby as host', () async {
    server.handler = (method, args) => roomJson(players: [me]);

    await game.createRoom(10);

    expect(server.started, isTrue);
    expect(server.callsTo('CreateRoom'), [
      [10],
    ]);
    expect(game.phase, LivePhase.lobby);
    expect(game.room!.code, 'ABC234');
    expect(game.isHost, isTrue);
  });

  test('joining tidies up the code and is not host', () async {
    server.handler = (method, args) => roomJson(hostUserId: 2);

    await game.joinRoom(' abc234 ');

    expect(server.callsTo('JoinRoom'), [
      ['ABC234'],
    ]);
    expect(game.isHost, isFalse);
  });

  test('a refused join throws the server message and stays out', () async {
    server.handler = (method, args) => throw const LiveError(
      'No room with that code. Check it and try again.',
    );

    await expectLater(
      game.joinRoom('ZZZZZZ'),
      throwsA(
        isA<LiveError>().having(
          (e) => e.message,
          'message',
          'No room with that code. Check it and try again.',
        ),
      ),
    );
    expect(game.phase, LivePhase.idle);
    expect(server.stopped, isTrue);
  });

  test('plays through a question to the podium', () async {
    server.handler = (method, args) => roomJson();
    await game.joinRoom('ABC234');

    server.emit('GameStarting', {'countdownMs': 3000, 'questionCount': 10});
    expect(game.phase, LivePhase.starting);

    server.emit('QuestionStarted', questionJson(number: 1));
    expect(game.phase, LivePhase.question);
    expect(game.question!.options, hasLength(4));

    await game.answer(2);
    await game.answer(3); // Only the first pick counts.
    expect(server.callsTo('Answer'), [
      [1, 2],
    ]);
    expect(game.myPick, 2);
    expect(game.answered, contains(1));

    server.emit('PlayersAnswered', {
      'number': 1,
      'userIds': [1, 2],
      'waiting': 0,
    });
    expect(game.answered, {1, 2});

    server.emit('QuestionEnded', resultJson());
    expect(game.phase, LivePhase.reveal);
    expect(game.standings.first.displayName, 'kobe24');

    server.emit('GameOver', gameOverJson());
    expect(game.phase, LivePhase.gameOver);
    expect(finished, 1);
    expect(game.gameOver!.standings, hasLength(3));

    game.backToLobby();
    expect(game.phase, LivePhase.lobby);
  });

  test('a refused answer lets the player pick again', () async {
    server.handler = (method, args) => method == 'Answer'
        ? throw const LiveError("Time's up for that question.")
        : roomJson();
    await game.joinRoom('ABC234');
    server.emit('QuestionStarted', questionJson());

    await game.answer(0);

    expect(game.myPick, isNull);
    expect(game.error, "Time's up for that question.");
  });

  test('being removed ends the game with the reason', () async {
    server.handler = (method, args) => roomJson();
    await game.joinRoom('ABC234');

    server.emit('Kicked', 'The host removed you from the room.');

    expect(game.phase, LivePhase.ended);
    expect(game.endedMessage, 'The host removed you from the room.');

    await game.leave();
    expect(game.phase, LivePhase.idle);
    expect(server.callsTo('LeaveRoom'), isEmpty);
    expect(server.stopped, isTrue);
  });

  test('leaving the lobby tells the server and disconnects', () async {
    server.handler = (method, args) => roomJson();
    await game.joinRoom('ABC234');

    await game.leave();

    expect(server.callsTo('LeaveRoom'), hasLength(1));
    expect(server.stopped, isTrue);
    expect(game.room, isNull);
  });

  test('rejoins the room after the connection comes back', () async {
    server.handler = (method, args) => roomJson();
    await game.joinRoom('ABC234');

    server.reconnect();
    await Future<void>.delayed(Duration.zero);

    expect(server.callsTo('JoinRoom'), hasLength(2));
    expect(game.phase, LivePhase.lobby);
  });

  test('losing the connection for good ends the game', () async {
    server.handler = (method, args) => roomJson();
    await game.joinRoom('ABC234');

    server.close();

    expect(game.phase, LivePhase.ended);
    expect(game.endedMessage, 'Lost the connection to the game.');
  });

  test('pulls the readable message out of a hub error', () {
    final error = LiveError.from(
      GeneralError(
        "An unexpected error occurred invoking 'JoinRoom' on the server. "
        'HubException: That room is full.',
      ),
    );
    expect(error.message, 'That room is full.');
    expect(
      LiveError.from(GeneralError('socket closed')).message,
      LiveError.network,
    );
    expect(LiveError.from(Exception('?')).message, LiveError.unknown);
  });
}
