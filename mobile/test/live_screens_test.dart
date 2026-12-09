import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:dykb/live/live_connection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';
import 'support/live_json.dart';

/// A logged-in app (as kobe24, id 1) whose fake API serves one sport with one
/// category, for the room's category picker.
Future<TestApp> liveApp() async {
  final app = TestApp((RequestOptions request) {
    switch (request.path) {
      case '/me':
        return jsonResponse(200, {
          'id': 1,
          'email': 'k@b.co',
          'displayName': 'kobe24',
        });
      case '/sports':
        return jsonResponse(200, [
          {'id': 2, 'name': 'NFL'},
        ]);
      case '/sports/2/categories':
        return jsonResponse(200, [
          {'id': 10, 'name': 'Records & Stats', 'sportId': 2},
        ]);
    }
    return jsonResponse(200, []);
  });
  await app.store.write('auth_token', 'saved-token');
  await app.store.write(
    'auth_user',
    jsonEncode({'id': 1, 'email': 'k@b.co', 'displayName': 'kobe24'}),
  );
  return app;
}

Future<void> openChallenge(WidgetTester tester, TestApp app) async {
  usePhoneScreen(tester);
  await launch(tester, app);
  await tester.tap(find.bySemanticsLabel('Challenge'));
  await settle(tester);
}

/// Joins room ABC234 from the Challenge tab and lands in its lobby.
Future<void> joinRoom(WidgetTester tester, TestApp app) async {
  await openChallenge(tester, app);
  await tester.enterText(find.byKey(const Key('room-code')), 'abc234');
  await tester.pump();
  await tester.tap(find.text('Join room'));
  await settle(tester);
}

/// Pushes a server event and lets the screen swap over.
Future<void> emit(
  WidgetTester tester,
  TestApp app,
  String event,
  Object? payload,
) async {
  app.live.emit(event, payload);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('joins a room with a code and waits for the host', (
    tester,
  ) async {
    final app = await liveApp();
    app.live.handler = (method, args) => roomJson(hostUserId: 2);

    await joinRoom(tester, app);

    expect(app.live.callsTo('JoinRoom'), [
      ['ABC234'],
    ]);
    expect(find.text('ABC234'), findsOneWidget);
    expect(find.text('Records & Stats'), findsOneWidget);
    expect(find.text('HOST'), findsOneWidget);
    expect(find.text('YOU'), findsOneWidget);
    expect(find.text('Waiting for shaq to start…'), findsOneWidget);
    expect(find.text('Start game'), findsNothing);
    expect(find.text('Change'), findsNothing);
    expect(find.byTooltip('Remove shaq'), findsNothing);
  });

  testWidgets('Join stays off until all 6 characters are in', (tester) async {
    final app = await liveApp();
    await openChallenge(tester, app);

    await tester.enterText(find.byKey(const Key('room-code')), 'abc');
    await tester.pump();
    await tester.tap(find.text('Join room'));
    await tester.pump();

    expect(app.live.calls, isEmpty);
    expect(find.text('A'), findsOneWidget);
    expect(find.text('C'), findsOneWidget);
  });

  testWidgets('shows why a code was refused', (tester) async {
    final app = await liveApp();
    app.live.handler = (method, args) => throw const LiveError(
      'No room with that code. Check it and try again.',
    );

    await joinRoom(tester, app);

    expect(
      find.text('No room with that code. Check it and try again.'),
      findsOneWidget,
    );
    expect(find.text('Join with a code'), findsOneWidget);
  });

  testWidgets(
    'host creates a room, picks a category and can start once a friend joins',
    (tester) async {
      final app = await liveApp();
      app.live.handler = (method, args) => roomJson(players: [me]);
      await openChallenge(tester, app);

      await tester.tap(find.text('Create room'));
      await settleRequest(tester);
      await tester.tap(find.text('Football'));
      await settleRequest(tester);
      await tester.tap(find.text('Records & Stats'));
      await settle(tester);

      expect(app.live.callsTo('CreateRoom'), [
        [10],
      ]);
      expect(find.text('Needs at least 2 players'), findsOneWidget);
      await tester.tap(find.text('Start game'));
      expect(app.live.callsTo('StartGame'), isEmpty);

      await emit(tester, app, 'RoomUpdated', roomJson(players: [me, shaq]));
      expect(find.text('Needs at least 2 players'), findsNothing);
      await tester.tap(find.text('Start game'));
      await tester.pump();
      expect(app.live.callsTo('StartGame'), hasLength(1));
    },
  );

  testWidgets('host can remove a player after confirming', (tester) async {
    final app = await liveApp();
    app.live.handler = (method, args) => roomJson();
    await joinRoom(tester, app);

    expect(find.byTooltip('Remove kobe24'), findsNothing);
    await tester.tap(find.byTooltip('Remove shaq'));
    await settle(tester);
    expect(find.text('Remove shaq?'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await settle(tester);

    expect(app.live.callsTo('KickPlayer'), [
      [2],
    ]);
  });

  testWidgets('a removed player is told why and can go back', (tester) async {
    final app = await liveApp();
    app.live.handler = (method, args) => roomJson(hostUserId: 2);
    await joinRoom(tester, app);

    await emit(tester, app, 'Kicked', 'The host removed you from the room.');
    expect(find.text('The host removed you from the room.'), findsOneWidget);

    await tester.tap(find.text('Back to Challenge'));
    await settle(tester);
    expect(find.text('Join with a code'), findsOneWidget);
  });

  testWidgets('answers a question, then sees the standings', (tester) async {
    final app = await liveApp();
    app.live.handler = (method, args) => roomJson(hostUserId: 2);
    await joinRoom(tester, app);

    await emit(tester, app, 'QuestionStarted', questionJson());
    expect(find.text('Question 1 of 10'), findsOneWidget);
    expect(find.text('Waiting for 2 more…'), findsOneWidget);

    await tester.tap(find.text('Tom Brady'));
    await tester.pump();
    expect(app.live.callsTo('Answer'), [
      [1, 2],
    ]);
    expect(find.text('LOCKED IN'), findsOneWidget);
    expect(find.text('Waiting for 1 more…'), findsOneWidget);

    await emit(tester, app, 'QuestionEnded', resultJson());
    expect(find.text('Correct! +86'), findsOneWidget);
    expect(find.text('How the room answered'), findsOneWidget);
    expect(find.text('YOU'), findsOneWidget);
    expect(find.textContaining('Next question in'), findsOneWidget);
  });

  testWidgets('the podium shows the winner, where you finished and XP', (
    tester,
  ) async {
    final app = await liveApp();
    app.live.handler = (method, args) => roomJson(hostUserId: 2);
    await joinRoom(tester, app);

    await emit(tester, app, 'GameOver', gameOverJson());
    expect(find.text('Final results'), findsOneWidget);
    expect(find.text('duncan'), findsOneWidget);
    expect(find.text('You finished 2nd of 3'), findsOneWidget);
    expect(find.text('8 of 10 correct · 44 pts behind 1st'), findsOneWidget);
    expect(find.text('+100 XP'), findsOneWidget);

    await tester.tap(find.text('Rematch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('ABC234'), findsOneWidget);
  });

  testWidgets('leaving mid-game asks first', (tester) async {
    final app = await liveApp();
    app.live.handler = (method, args) => roomJson(hostUserId: 2);
    await joinRoom(tester, app);
    await emit(tester, app, 'QuestionStarted', questionJson());

    await tester.tap(find.bySemanticsLabel('Back'));
    await settle(tester);
    expect(find.text('Leave this game?'), findsOneWidget);
    await tester.tap(find.text('Keep playing'));
    await settle(tester);
    expect(app.live.callsTo('LeaveRoom'), isEmpty);

    await tester.tap(find.bySemanticsLabel('Back'));
    await settle(tester);
    await tester.tap(find.text('Leave game'));
    await settle(tester);
    expect(app.live.callsTo('LeaveRoom'), hasLength(1));
    expect(find.text('Join with a code'), findsOneWidget);
  });
}
