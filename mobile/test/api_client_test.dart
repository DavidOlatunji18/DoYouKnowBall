import 'package:dio/dio.dart';
import 'package:dykb/api/api_client.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  ApiClient client(
    FakeAdapter adapter, {
    String? token,
    void Function()? onUnauthorized,
    List<Duration> retryDelays = const [],
  }) => ApiClient(
    baseUrl: 'http://api.test',
    token: () => token,
    onUnauthorized: onUnauthorized,
    dio: Dio()..httpClientAdapter = adapter,
    retryDelays: retryDelays,
  );

  const twoRetries = [Duration.zero, Duration.zero];

  test('login parses the token and user', () async {
    final adapter = FakeAdapter(
      (_) => jsonResponse(200, authJson(displayName: 'LeBron')),
    );

    final result = await client(
      adapter,
    ).login(emailOrUsername: 'a@b.co', password: 'password123');

    expect(result.token, 'jwt-token');
    expect(result.user.displayName, 'LeBron');
    expect(adapter.requests.single.path, '/auth/login');
  });

  test('the saved token is sent as a bearer header', () async {
    final adapter = FakeAdapter((_) => jsonResponse(200, authJson()));

    await client(
      adapter,
      token: 'abc',
    ).login(emailOrUsername: 'a@b.co', password: 'password123');

    expect(adapter.requests.single.headers['Authorization'], 'Bearer abc');
  });

  test('API errors surface the server message', () async {
    final adapter = FakeAdapter(
      (_) => jsonResponse(401, {'error': 'Incorrect email or password.'}),
    );
    var unauthorizedCalls = 0;

    final call = client(
      adapter,
      onUnauthorized: () => unauthorizedCalls++,
    ).login(emailOrUsername: 'a@b.co', password: 'nope');

    await expectLater(
      call,
      throwsA(
        isA<ApiError>().having(
          (e) => e.message,
          'message',
          'Incorrect email or password.',
        ),
      ),
    );
    expect(
      unauthorizedCalls,
      0,
      reason: 'a failed login is not an expired session',
    );
  });

  test('unreadable error bodies fall back to a friendly message', () async {
    final adapter = FakeAdapter(
      (_) => ResponseBody.fromString('<html>Bad Gateway</html>', 502),
    );

    final call = client(
      adapter,
    ).login(emailOrUsername: 'a@b.co', password: 'x');

    await expectLater(
      call,
      throwsA(
        isA<ApiError>().having((e) => e.message, 'message', ApiError.unknown),
      ),
    );
  });

  test('network failures become a connection message', () async {
    final adapter = FakeAdapter(
      (request) => throw DioException.connectionError(
        requestOptions: request,
        reason: 'refused',
      ),
    );

    final call = client(
      adapter,
    ).login(emailOrUsername: 'a@b.co', password: 'x');

    await expectLater(
      call,
      throwsA(
        isA<ApiError>().having((e) => e.message, 'message', ApiError.network),
      ),
    );
  });

  test('a read that fails while the database restarts is retried', () async {
    var calls = 0;
    final adapter = FakeAdapter((request) {
      calls++;
      if (calls == 1) {
        throw DioException.connectionTimeout(
          requestOptions: request,
          timeout: const Duration(seconds: 10),
        );
      }
      if (calls == 2) {
        return jsonResponse(500, {'error': 'Something went wrong.'});
      }
      return jsonResponse(200, [
        {'id': 1, 'name': 'NFL'},
      ]);
    });

    final sports = await client(adapter, retryDelays: twoRetries).sports();

    expect(sports.single.name, 'NFL');
    expect(adapter.requests, hasLength(3));
  });

  test('logging in is retried after a dropped connection', () async {
    var calls = 0;
    final adapter = FakeAdapter((request) {
      if (++calls == 1) {
        throw DioException.connectionError(
          requestOptions: request,
          reason: 'reset',
        );
      }
      return jsonResponse(200, authJson());
    });

    final result = await client(
      adapter,
      retryDelays: twoRetries,
    ).login(emailOrUsername: 'a@b.co', password: 'password123');

    expect(result.token, 'jwt-token');
    expect(adapter.requests, hasLength(2));
  });

  test('it gives up after the last retry', () async {
    final adapter = FakeAdapter(
      (request) => throw DioException.connectionError(
        requestOptions: request,
        reason: 'refused',
      ),
    );

    final call = client(adapter, retryDelays: twoRetries).sports();

    await expectLater(
      call,
      throwsA(
        isA<ApiError>().having((e) => e.message, 'message', ApiError.network),
      ),
    );
    expect(adapter.requests, hasLength(3));
  });

  test(
    'a round is never submitted twice, even if the first try fails',
    () async {
      final adapter = FakeAdapter(
        (request) => throw DioException.receiveTimeout(
          requestOptions: request,
          timeout: const Duration(seconds: 15),
        ),
      );

      final call = client(adapter, retryDelays: twoRetries).submitGame('round');

      await expectLater(call, throwsA(isA<ApiError>()));
      expect(adapter.requests, hasLength(1));
    },
  );

  test('a rejected request is not retried', () async {
    final adapter = FakeAdapter(
      (_) => jsonResponse(404, {'error': 'Not found'}),
    );

    final call = client(adapter, retryDelays: twoRetries).sports();

    await expectLater(call, throwsA(isA<ApiError>()));
    expect(adapter.requests, hasLength(1));
  });
}
