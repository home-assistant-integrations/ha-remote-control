import 'dart:async';

import '../core/errors.dart';
import '../core/secure_config_store.dart';
import 'auth_client.dart';
import 'ha_websocket.dart';
import 'tokens.dart';

/// Hands out valid access tokens: loads stored tokens, refreshes them before
/// they expire and logs in again with the stored credentials when the
/// refresh token was revoked.
class AuthSession implements AccessTokenProvider {
  AuthSession({
    required this.client,
    required this.store,
    required this.username,
    required this.password,
    DateTime Function()? now,
    this.refreshMargin = const Duration(seconds: 60),
  }) : _now = now ?? DateTime.now;

  final AuthClient client;
  final TokenStore store;
  final String username;
  final String password;
  final Duration refreshMargin;
  final DateTime Function() _now;

  HaTokens? _tokens;
  bool _loaded = false;
  Future<HaTokens>? _inFlight;

  /// A valid access token, refreshing or logging in first if needed.
  /// Concurrent callers share one refresh/login request.
  @override
  Future<String> validAccessToken() async {
    if (_inFlight != null) return (await _inFlight!).accessToken;

    if (!_loaded) {
      _tokens ??= await store.readTokens();
      _loaded = true;
    }
    final tokens = _tokens;
    if (tokens != null && !tokens.expiresWithin(refreshMargin, _now())) {
      return tokens.accessToken;
    }
    return (await _renew(tokens)).accessToken;
  }

  /// Marks the current access token as invalid (e.g. after `auth_invalid`)
  /// and returns a fresh one.
  @override
  Future<String> forceRefresh() {
    final tokens = _tokens;
    if (tokens != null && _inFlight == null) {
      _tokens = tokens.copyWith(
        expiresAt: DateTime.fromMillisecondsSinceEpoch(0),
      );
    }
    return validAccessToken();
  }

  Future<HaTokens> _renew(HaTokens? current) {
    return _inFlight ??= () async {
      try {
        final next = current == null
            ? await _login()
            : await _refreshOrLogin(current);
        _tokens = next;
        await store.writeTokens(next);
        return next;
      } finally {
        _inFlight = null;
      }
    }();
  }

  Future<HaTokens> _refreshOrLogin(HaTokens current) async {
    try {
      return await client.refresh(current);
    } on RefreshRejected {
      return _login();
    }
  }

  Future<HaTokens> _login() => client.login(username, password);
}
