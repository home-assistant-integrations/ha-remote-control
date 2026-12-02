import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/core/errors.dart';
import 'package:ha_remote_control/core/secure_config_store.dart';
import 'package:ha_remote_control/ha/auth_client.dart';
import 'package:ha_remote_control/ha/auth_session.dart';
import 'package:ha_remote_control/ha/tokens.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final base = Uri.parse('http://ha.local:8123');
final t0 = DateTime.utc(2030, 1, 1, 12);

/// Fake HA auth endpoints.
class FakeHaAuth {
  FakeHaAuth({this.password = 'pw', this.mfa = false});

  final String password;
  final bool mfa;
  bool refreshValid = true;
  int loginCount = 0;
  int refreshCount = 0;
  Duration refreshDelay = Duration.zero;

  late final client = MockClient((req) async {
    final path = req.url.path;
    if (path == '/auth/login_flow') {
      final body = jsonDecode(req.body) as Map;
      expect(body['client_id'], haClientId);
      expect(body['redirect_uri'], haRedirectUri);
      return http.Response(jsonEncode({'flow_id': 'f1', 'type': 'form'}), 200);
    }
    if (path == '/auth/login_flow/f1') {
      final body = jsonDecode(req.body) as Map;
      if (body['password'] != password) {
        return http.Response(
          jsonEncode({
            'type': 'form',
            'errors': {'base': 'invalid_auth'},
          }),
          200,
        );
      }
      if (mfa) {
        return http.Response(
          jsonEncode({'type': 'form', 'step_id': 'mfa', 'errors': {}}),
          200,
        );
      }
      return http.Response(
        jsonEncode({'type': 'create_entry', 'result': 'code1'}),
        200,
      );
    }
    if (path == '/auth/token') {
      final form = req.bodyFields;
      if (form['grant_type'] == 'authorization_code') {
        loginCount++;
        return http.Response(
          jsonEncode({
            'access_token': 'access$loginCount',
            'refresh_token': 'refresh$loginCount',
            'expires_in': 1800,
          }),
          200,
        );
      }
      refreshCount++;
      await Future<void>.delayed(refreshDelay);
      if (!refreshValid) {
        return http.Response(jsonEncode({'error': 'invalid_grant'}), 400);
      }
      return http.Response(
        jsonEncode({
          'access_token': 'refreshed$refreshCount',
          'expires_in': 1800,
        }),
        200,
      );
    }
    return http.Response('not found', 404);
  });
}

void main() {
  group('AuthClient', () {
    test('login success returns tokens', () async {
      final fake = FakeHaAuth();
      final c = AuthClient(
        baseUrl: base,
        httpClient: fake.client,
        now: () => t0,
      );
      final tokens = await c.login('u', 'pw');
      expect(tokens.accessToken, 'access1');
      expect(tokens.refreshToken, 'refresh1');
      expect(tokens.expiresAt, t0.add(const Duration(seconds: 1800)));
    });

    test('invalid auth', () async {
      final fake = FakeHaAuth();
      final c = AuthClient(baseUrl: base, httpClient: fake.client);
      await expectLater(
        c.login('u', 'wrong'),
        throwsA(isA<InvalidCredentials>()),
      );
    });

    test('MFA step is not supported', () async {
      final fake = FakeHaAuth(mfa: true);
      final c = AuthClient(baseUrl: base, httpClient: fake.client);
      await expectLater(c.login('u', 'pw'), throwsA(isA<MfaNotSupported>()));
    });

    test('unreachable server', () async {
      final c = AuthClient(
        baseUrl: base,
        httpClient: MockClient((_) => throw const SocketException('down')),
      );
      await expectLater(c.login('u', 'pw'), throwsA(isA<ServerUnreachable>()));
    });

    test('timeout maps to unreachable', () async {
      final c = AuthClient(
        baseUrl: base,
        timeout: const Duration(milliseconds: 10),
        httpClient: MockClient((_) => Completer<http.Response>().future),
      );
      await expectLater(c.login('u', 'pw'), throwsA(isA<ServerUnreachable>()));
    });

    test('rejected refresh', () async {
      final fake = FakeHaAuth()..refreshValid = false;
      final c = AuthClient(baseUrl: base, httpClient: fake.client);
      final tokens = HaTokens(
        accessToken: 'a',
        refreshToken: 'r',
        expiresAt: t0,
      );
      await expectLater(c.refresh(tokens), throwsA(isA<RefreshRejected>()));
    });
  });

  group('AuthSession', () {
    late DateTime now;
    late FakeHaAuth fake;
    late InMemorySecureConfigStore store;

    AuthSession session({String password = 'pw'}) => AuthSession(
      client: AuthClient(
        baseUrl: base,
        httpClient: fake.client,
        now: () => now,
      ),
      store: store,
      username: 'u',
      password: password,
      now: () => now,
    );

    setUp(() {
      now = t0;
      fake = FakeHaAuth();
      store = InMemorySecureConfigStore();
    });

    test('logs in when no tokens stored and persists them', () async {
      final s = session();
      expect(await s.validAccessToken(), 'access1');
      expect(store.tokens!.refreshToken, 'refresh1');
      expect(await s.validAccessToken(), 'access1');
      expect(fake.loginCount, 1);
    });

    test('refreshes expired token before use', () async {
      store.tokens = HaTokens(
        accessToken: 'old',
        refreshToken: 'r',
        expiresAt: t0.add(const Duration(seconds: 30)),
      );
      final s = session();
      expect(await s.validAccessToken(), 'refreshed1');
      expect(fake.loginCount, 0);
      expect(store.tokens!.accessToken, 'refreshed1');
    });

    test('concurrent callers share a single refresh', () async {
      store.tokens = HaTokens(
        accessToken: 'old',
        refreshToken: 'r',
        expiresAt: t0,
      );
      fake.refreshDelay = const Duration(milliseconds: 20);
      final s = session();
      final results = await Future.wait([
        s.validAccessToken(),
        s.validAccessToken(),
        s.validAccessToken(),
      ]);
      expect(results.toSet(), {'refreshed1'});
      expect(fake.refreshCount, 1);
    });

    test('revoked refresh token falls back to silent re-login', () async {
      store.tokens = HaTokens(
        accessToken: 'old',
        refreshToken: 'r',
        expiresAt: t0,
      );
      fake.refreshValid = false;
      final s = session();
      expect(await s.validAccessToken(), 'access1');
      expect(fake.loginCount, 1);
    });

    test(
      'revoked refresh + changed password surfaces InvalidCredentials',
      () async {
        store.tokens = HaTokens(
          accessToken: 'old',
          refreshToken: 'r',
          expiresAt: t0,
        );
        fake.refreshValid = false;
        final s = session(password: 'outdated');
        await expectLater(
          s.validAccessToken(),
          throwsA(isA<InvalidCredentials>()),
        );
      },
    );

    test('forceRefresh renews a still-valid token', () async {
      store.tokens = HaTokens(
        accessToken: 'old',
        refreshToken: 'r',
        expiresAt: t0.add(const Duration(hours: 1)),
      );
      final s = session();
      expect(await s.validAccessToken(), 'old');
      expect(await s.forceRefresh(), 'refreshed1');
    });
  });
}
