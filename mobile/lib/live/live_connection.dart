import 'dart:async';

import 'package:signalr_netcore/errors.dart';
import 'package:signalr_netcore/signalr_client.dart';

/// A live link to the game server's hub. [LiveGame] talks to this rather than to
/// SignalR directly, so tests can swap in a fake.
abstract class LiveConnection {
  Future<void> start();
  Future<void> stop();

  /// Calls a hub method and returns its result as decoded JSON. Throws
  /// [LiveError] with a message that's safe to show the player.
  Future<Object?> invoke(String method, [List<Object> args = const []]);

  /// Listens for a server event. The handler gets the event's single argument.
  void on(String event, void Function(Object? payload) handler);

  /// Fires after a dropped connection comes back. The server forgets which room a
  /// new connection belongs to, so [LiveGame] rejoins.
  set onReconnected(void Function() callback);

  /// Fires when the connection is lost for good.
  set onClosed(void Function() callback);
}

class LiveError implements Exception {
  const LiveError(this.message);

  final String message;

  static const network =
      "Can't reach the game server. Check your connection and try again.";
  static const unknown = 'Something went wrong. Please try again.';

  /// Pulls the player-facing text out of a hub error. The server's messages
  /// arrive as "An unexpected error occurred invoking 'X' on the server.
  /// HubException: (message)".
  static LiveError from(Object error) {
    final text = error is GeneralError
        ? error.message
        : error is LiveError
        ? error.message
        : null;
    if (text == null) return const LiveError(unknown);
    const marker = 'HubException: ';
    final at = text.indexOf(marker);
    if (at >= 0) return LiveError(text.substring(at + marker.length).trim());
    return const LiveError(network);
  }

  @override
  String toString() => 'LiveError: $message';
}

class SignalRLiveConnection implements LiveConnection {
  SignalRLiveConnection({
    required String url,
    required String? Function() token,
  }) : _hub = HubConnectionBuilder()
           .withUrl(
             url,
             options: HttpConnectionOptions(
               accessTokenFactory: () async => token() ?? '',
               requestTimeout: 15000,
             ),
           )
           .withAutomaticReconnect(retryDelays: [0, 2000, 5000, 10000, 10000])
           .build();

  final HubConnection _hub;

  @override
  Future<void> start() async {
    if (_hub.state == HubConnectionState.Connected) return;
    try {
      await _hub.start();
    } catch (_) {
      throw const LiveError(LiveError.network);
    }
  }

  @override
  Future<void> stop() => _hub.stop();

  @override
  Future<Object?> invoke(String method, [List<Object> args = const []]) async {
    try {
      return await _hub.invoke(method, args: args);
    } catch (e) {
      throw LiveError.from(e);
    }
  }

  @override
  void on(String event, void Function(Object? payload) handler) {
    _hub.on(
      event,
      (args) => handler(args == null || args.isEmpty ? null : args.first),
    );
  }

  @override
  set onReconnected(void Function() callback) =>
      _hub.onreconnected(({connectionId}) => callback());

  @override
  set onClosed(void Function() callback) =>
      _hub.onclose(({error}) => callback());
}
