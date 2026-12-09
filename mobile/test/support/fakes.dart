import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dykb/api/api_client.dart';
import 'package:dykb/auth/session.dart';
import 'package:dykb/live/live_connection.dart';
import 'package:dykb/main.dart';
import 'package:dykb/screens/splash_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the network: every request goes to [handler] instead of a server.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions request) handler;
  final requests = <RequestOptions>[];

  /// The one request made to [path]; fails if there were none or several.
  RequestOptions requestTo(String path) =>
      requests.where((r) => r.path == path).single;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(int status, Object body) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

Map<String, dynamic> authJson({String displayName = 'kobe'}) => {
  'token': 'jwt-token',
  'user': {'id': 7, 'email': 'kobe@example.com', 'displayName': displayName},
};

/// The whole app wired to an in-memory session and a fake API.
class TestApp {
  TestApp(ResponseBody Function(RequestOptions request) handler)
    : adapter = FakeAdapter(handler) {
    session = Session(store);
    api = ApiClient(
      baseUrl: 'http://api.test',
      token: () => session.token,
      onUnauthorized: session.signOut,
      dio: Dio()..httpClientAdapter = adapter,
      // Screens are tested against failures as they arrive; retries have their
      // own tests in api_client_test.dart.
      retryDelays: const [],
    );
  }

  final FakeAdapter adapter;
  final store = MemoryTokenStore();
  late final Session session;
  late final ApiClient api;

  /// The live game server, for head-to-head tests.
  final live = FakeLiveConnection();

  Widget build() =>
      DykbApp(session: session, api: api, connectLive: () => live);
}

/// Stands in for the live game server. Hub calls go to [handler] (by method
/// name); tests push server events with [emit].
class FakeLiveConnection implements LiveConnection {
  Object? Function(String method, List<Object> args) handler = (method, args) =>
      null;
  final calls = <(String, List<Object>)>[];
  final _handlers = <String, void Function(Object?)>{};
  void Function() _reconnected = () {};
  void Function() _closed = () {};
  bool started = false;
  bool stopped = false;

  /// Calls made to [method], newest last.
  List<List<Object>> callsTo(String method) => [
    for (final c in calls)
      if (c.$1 == method) c.$2,
  ];

  /// Sends a server event to the app.
  void emit(String event, Object? payload) => _handlers[event]?.call(payload);

  void reconnect() => _reconnected();
  void close() => _closed();

  @override
  Future<void> start() async => started = true;

  @override
  Future<void> stop() async => stopped = true;

  @override
  Future<Object?> invoke(String method, [List<Object> args = const []]) async {
    calls.add((method, args));
    return handler(method, args);
  }

  @override
  void on(String event, void Function(Object? payload) handler) =>
      _handlers[event] = handler;

  @override
  set onReconnected(void Function() callback) => _reconnected = callback;

  @override
  set onClosed(void Function() callback) => _closed = callback;
}

/// Runs a test on an iPhone-sized screen instead of the default 800x600 window.
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1179, 2556);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Lets the router handle a navigation, then finishes the page transition.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
}

/// Waits out a request to the fake API, then the navigation it triggers.
Future<void> settleRequest(WidgetTester tester) async {
  await settle(tester);
  await settle(tester);
}

/// Starts the app and waits for the splash screen to hand over to Welcome or Home.
Future<void> launch(WidgetTester tester, TestApp app) async {
  await tester.pumpWidget(app.build());
  await tester.pump(SplashScreen.minimumDuration);
  await settleRequest(tester);
}
