import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException, HandshakeException;

import 'package:http/http.dart' as http;

import '../core/errors.dart';
import 'tokens.dart';

/// Identifies this app to Home Assistant (shown in the user's refresh token
/// list). Home Assistant accepts the redirect URI without fetching the
/// client id page because both share scheme and host.
const String haClientId = 'https://ha-remote-control.app/';
const String haRedirectUri = 'https://ha-remote-control.app/auth_callback';

/// Talks to Home Assistant's auth API (`/auth/login_flow`, `/auth/token`).
class AuthClient {
  AuthClient({
    required this.baseUrl,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 10),
    DateTime Function()? now,
  }) : _http = httpClient ?? http.Client(),
       _now = now ?? DateTime.now;

  final Uri baseUrl;
  final Duration timeout;
  final http.Client _http;
  final DateTime Function() _now;

  /// Runs the full login: start flow, submit credentials, exchange the code.
  Future<HaTokens> login(String username, String password) async {
    final flowId = await startLoginFlow();
    final code = await submitCredentials(flowId, username, password);
    return exchangeCode(code);
  }

  /// `POST /auth/login_flow` → flow id.
  Future<String> startLoginFlow() async {
    final body = await _postJson('/auth/login_flow', {
      'client_id': haClientId,
      'handler': ['homeassistant', null],
      'redirect_uri': haRedirectUri,
    });
    final flowId = body['flow_id'];
    if (flowId is! String) {
      throw const HaProtocolError('Login flow did not return a flow id');
    }
    return flowId;
  }

  /// `POST /auth/login_flow/{flowId}` with the credentials → auth code.
  Future<String> submitCredentials(
    String flowId,
    String username,
    String password,
  ) async {
    final body = await _postJson('/auth/login_flow/$flowId', {
      'client_id': haClientId,
      'username': username,
      'password': password,
    });
    switch (body['type']) {
      case 'create_entry':
        final code = body['result'];
        if (code is String) return code;
        throw const HaProtocolError('Login flow returned no code');
      case 'form':
        final errors = body['errors'];
        if (errors is Map && errors['base'] == 'invalid_auth') {
          throw const InvalidCredentials();
        }
        // Any further step (e.g. step_id "mfa") needs extra input.
        throw const MfaNotSupported();
      case 'abort':
        throw HaProtocolError('Login aborted: ${body['reason']}');
      default:
        throw HaProtocolError('Unexpected login response: ${body['type']}');
    }
  }

  /// `POST /auth/token` with `grant_type=authorization_code`.
  Future<HaTokens> exchangeCode(String code) async {
    final body = await _postToken({
      'grant_type': 'authorization_code',
      'code': code,
      'client_id': haClientId,
    });
    final refresh = body['refresh_token'];
    if (refresh is! String) {
      throw const HaProtocolError('Token response without refresh token');
    }
    return HaTokens(
      accessToken: body['access_token'] as String,
      refreshToken: refresh,
      expiresAt: _expiry(body),
    );
  }

  /// `POST /auth/token` with `grant_type=refresh_token`. Throws
  /// [RefreshRejected] when Home Assistant rejects the refresh token.
  Future<HaTokens> refresh(HaTokens tokens) async {
    final body = await _postToken({
      'grant_type': 'refresh_token',
      'refresh_token': tokens.refreshToken,
      'client_id': haClientId,
    }, onBadRequest: () => throw const RefreshRejected());
    return tokens.copyWith(
      accessToken: body['access_token'] as String,
      expiresAt: _expiry(body),
    );
  }

  DateTime _expiry(Map<String, dynamic> body) => _now().add(
    Duration(seconds: (body['expires_in'] as num?)?.toInt() ?? 1800),
  );

  Future<Map<String, dynamic>> _postJson(
    String path,
    Map<String, dynamic> json,
  ) => _send(
    () => _http.post(
      baseUrl.replace(path: path),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode(json),
    ),
  );

  Future<Map<String, dynamic>> _postToken(
    Map<String, String> form, {
    Never Function()? onBadRequest,
  }) => _send(
    () => _http.post(baseUrl.replace(path: '/auth/token'), body: form),
    onBadRequest: onBadRequest,
  );

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request, {
    Never Function()? onBadRequest,
  }) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on SocketException {
      throw const ServerUnreachable();
    } on HandshakeException {
      throw const ServerUnreachable(
        'Secure connection to Home Assistant failed',
      );
    } on TimeoutException {
      throw const ServerUnreachable();
    } on http.ClientException {
      throw const ServerUnreachable();
    }

    if (response.statusCode == 400 && onBadRequest != null) onBadRequest();
    if (response.statusCode == 401 || response.statusCode == 403) {
      throw const InvalidCredentials();
    }
    if (response.statusCode == 404) {
      throw const ServerUnreachable('No Home Assistant found at this address');
    }
    if (response.statusCode >= 400) {
      throw HaProtocolError('HTTP ${response.statusCode}');
    }
    try {
      return jsonDecode(response.body) as Map<String, dynamic>;
    } on Object {
      throw const ServerUnreachable('No Home Assistant found at this address');
    }
  }

  void close() => _http.close();
}
