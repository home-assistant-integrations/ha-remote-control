import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/errors.dart';

typedef ChannelFactory = WebSocketChannel Function(Uri uri);

/// Source of access tokens for the WebSocket handshake.
abstract interface class AccessTokenProvider {
  Future<String> validAccessToken();
  Future<String> forceRefresh();
}

/// One persistent, authenticated connection to `/api/websocket`.
///
/// Commands get an id and complete with the `result` payload, or fail with
/// [ServiceCallFailed] (server error) or [ServerUnreachable] (connection).
/// When the socket is closed, the next command reconnects first; a command
/// is never re-sent after it was written.
class HaWebSocket {
  HaWebSocket({
    required Uri baseUrl,
    required this.auth,
    ChannelFactory? connect,
    this.timeout = const Duration(seconds: 10),
  }) : uri = baseUrl.replace(
         scheme: baseUrl.scheme == 'https' ? 'wss' : 'ws',
         path: '/api/websocket',
       ),
       _connect = connect ?? WebSocketChannel.connect;

  final Uri uri;
  final AccessTokenProvider auth;
  final Duration timeout;
  final ChannelFactory _connect;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Future<void>? _connecting;
  bool _ready = false;
  int _nextId = 1;
  final Map<int, Completer<dynamic>> _pending = {};

  /// Handshake progress for the current channel.
  Completer<String>? _handshake;

  bool get isConnected => _ready;

  /// Connects and authenticates (no-op when already connected). Concurrent
  /// callers share one attempt.
  Future<void> connect() {
    if (_ready) return Future.value();
    return _connecting ??= _connectWithRetry().whenComplete(
      () => _connecting = null,
    );
  }

  Future<void> _connectWithRetry() async {
    var result = await _open(await auth.validAccessToken());
    if (result == 'auth_invalid') {
      // Token was revoked/expired server-side: refresh and try once more.
      result = await _open(await auth.forceRefresh());
      if (result == 'auth_invalid') {
        throw const InvalidCredentials('Home Assistant rejected the token');
      }
    }
  }

  /// Opens a channel and runs the handshake; returns `auth_ok` or
  /// `auth_invalid`.
  Future<String> _open(String token) async {
    await _teardown();
    final channel = _connect(uri);
    _channel = channel;
    final handshake = _handshake = Completer<String>();
    try {
      await channel.ready.timeout(timeout);
    } on Object {
      await _teardown();
      throw const ServerUnreachable();
    }

    _subscription = channel.stream.listen(
      (data) => _onMessage(data, token),
      onError: (_) => _onClosed(),
      onDone: _onClosed,
      cancelOnError: true,
    );

    try {
      final result = await handshake.future.timeout(timeout);
      if (result == 'auth_ok') _ready = true;
      if (result == 'auth_invalid') await _teardown();
      return result;
    } on TimeoutException {
      await _teardown();
      throw const ServerUnreachable();
    }
  }

  void _onMessage(dynamic data, String token) {
    final Map<String, dynamic> msg;
    try {
      msg = jsonDecode(data as String) as Map<String, dynamic>;
    } on Object {
      return;
    }
    switch (msg['type']) {
      case 'auth_required':
        _channel?.sink.add(jsonEncode({'type': 'auth', 'access_token': token}));
      case 'auth_ok':
      case 'auth_invalid':
        final h = _handshake;
        if (h != null && !h.isCompleted) h.complete(msg['type'] as String);
      case 'result':
        final completer = _pending.remove(msg['id']);
        if (completer == null) return;
        if (msg['success'] == true) {
          completer.complete(msg['result']);
        } else {
          final error = msg['error'] as Map<String, dynamic>?;
          completer.completeError(
            ServiceCallFailed(
              error?['message'] as String? ?? 'Unknown error',
              code: error?['code'] as String?,
            ),
          );
        }
    }
  }

  void _onClosed() {
    _ready = false;
    final h = _handshake;
    if (h != null && !h.isCompleted) {
      h.completeError(const ServerUnreachable());
    }
    _failPending();
    _subscription = null;
    _channel = null;
  }

  void _failPending() {
    final pending = Map.of(_pending);
    _pending.clear();
    for (final c in pending.values) {
      if (!c.isCompleted) c.completeError(const ServerUnreachable());
    }
  }

  /// Sends [command] (without `id`) and returns its `result`.
  Future<dynamic> sendCommand(Map<String, dynamic> command) async {
    await connect();
    final channel = _channel;
    if (channel == null || !_ready) throw const ServerUnreachable();
    final id = _nextId++;
    final completer = Completer<dynamic>();
    _pending[id] = completer;
    channel.sink.add(jsonEncode({...command, 'id': id}));
    try {
      return await completer.future.timeout(timeout);
    } on TimeoutException {
      _pending.remove(id);
      throw const ServerUnreachable('Home Assistant did not respond');
    }
  }

  Future<void> _teardown() async {
    _ready = false;
    final sub = _subscription;
    final channel = _channel;
    _subscription = null;
    _channel = null;
    _failPending();
    await sub?.cancel();
    await channel?.sink.close();
  }

  /// Closes the connection; the next command reconnects.
  Future<void> close() => _teardown();
}
