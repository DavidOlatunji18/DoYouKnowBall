import 'package:flutter/material.dart';
import 'package:flutter_native_splash/flutter_native_splash.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'api/api_client.dart';
import 'auth/session.dart';
import 'config.dart';
import 'game_events.dart';
import 'live/live_connection.dart';
import 'live/live_game.dart';
import 'router.dart';
import 'theme.dart';

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();

  // Hold the native launch screen until the app's own splash (which looks the
  // same, plus a loader) has drawn its first frame. That screen removes it.
  FlutterNativeSplash.preserve(widgetsBinding: binding);
  final session = Session(const SecureTokenStore());

  final api = ApiClient(
    baseUrl: AppConfig.apiBaseUrl,
    token: () => session.token,
    onUnauthorized: session.signOut,
  );

  runApp(DykbApp(session: session, api: api));
}

class DykbApp extends StatefulWidget {
  const DykbApp({
    super.key,
    required this.session,
    required this.api,
    this.connectLive,
  });

  final Session session;
  final ApiClient api;

  /// Opens the link to the live game server. Tests pass a fake.
  final LiveConnection Function()? connectLive;

  @override
  State<DykbApp> createState() => _DykbAppState();
}

class _DykbAppState extends State<DykbApp> {
  late final GoRouter _router = createRouter(widget.session);
  final _gameEvents = GameEvents();
  late final _liveGame = LiveGame(
    connect:
        widget.connectLive ??
        () => SignalRLiveConnection(
          url: '${AppConfig.apiBaseUrl}/hubs/game',
          token: () => widget.session.token,
        ),
    myUserId: () => widget.session.user?.id,
    onGameFinished: _gameEvents.gameFinished,
  );

  @override
  void dispose() {
    _router.dispose();
    _gameEvents.dispose();
    _liveGame.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: widget.session),
        Provider.value(value: widget.api),
        ChangeNotifierProvider.value(value: _gameEvents),
        ChangeNotifierProvider.value(value: _liveGame),
      ],
      child: MaterialApp.router(
        title: 'Do You Know Ball?',
        theme: buildTheme(),
        routerConfig: _router,
        debugShowCheckedModeBanner: false,
      ),
    );
  }
}
