import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/core/errors.dart';
import 'package:ha_remote_control/ha/ha_api.dart';
import 'package:ha_remote_control/ha/ha_websocket.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// Fake Home Assistant WebSocket server for one connection.
class FakeServer {
  FakeServer({this.validTokens = const {'good'}, this.reply});

  final Set<String> validTokens;

  /// Builds the result message for a command (id is filled in).
  final Map<String, dynamic> Function(Map<String, dynamic> cmd)? reply;

  final List<Map<String, dynamic>> received = [];
  final List<FakeChannel> channels = [];
  bool unreachable = false;

  WebSocketChannel connect(Uri uri) {
    final ch = FakeChannel(this, unreachable: unreachable);
    channels.add(ch);
    return ch;
  }
}

class FakeChannel extends StreamChannelMixin<dynamic>
    implements WebSocketChannel {
  FakeChannel(this.server, {required bool unreachable})
    : _ready = unreachable
          ? Future<void>.error(Exception('refused'))
          : Future<void>.value() {
    _ready.ignore();
    _toClient.onListen = () =>
        _toClient.add(jsonEncode({'type': 'auth_required'}));
    _fromClient.stream.listen(_handle);
  }

  final FakeServer server;
  final Future<void> _ready;
  final _toClient = StreamController<dynamic>();
  final _fromClient = StreamController<dynamic>();

  void _handle(dynamic data) {
    final msg = jsonDecode(data as String) as Map<String, dynamic>;
    if (msg['type'] == 'auth') {
      final ok = server.validTokens.contains(msg['access_token']);
      _toClient.add(jsonEncode({'type': ok ? 'auth_ok' : 'auth_invalid'}));
      return;
    }
    server.received.add(msg);
    final r =
        server.reply?.call(msg) ??
        {'type': 'result', 'success': true, 'result': null};
    if (r.isEmpty) return; // never answer
    _toClient.add(jsonEncode({...r, 'id': msg['id']}));
  }

  /// Simulates the server dropping the connection.
  void drop() => _toClient.close();

  @override
  Stream<dynamic> get stream => _toClient.stream;

  @override
  WebSocketSink get sink => _FakeSink(_fromClient);

  @override
  Future<void> get ready => _ready;

  @override
  String? get protocol => null;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;
}

class _FakeSink implements WebSocketSink {
  _FakeSink(this._c);
  final StreamController<dynamic> _c;

  @override
  void add(dynamic data) => _c.add(data);
  @override
  void addError(Object error, [StackTrace? stackTrace]) {}
  @override
  Future<void> addStream(Stream<dynamic> stream) => stream.forEach(add);
  @override
  Future<void> close([int? closeCode, String? closeReason]) async {}
  @override
  Future<void> get done => Future.value();
}

class FakeTokens implements AccessTokenProvider {
  FakeTokens(this.tokens);
  final List<String> tokens;
  int refreshes = 0;
  int _i = 0;

  @override
  Future<String> validAccessToken() async => tokens[_i];

  @override
  Future<String> forceRefresh() async {
    refreshes++;
    _i = (_i + 1).clamp(0, tokens.length - 1);
    return tokens[_i];
  }
}

void main() {
  final base = Uri.parse('http://ha.local:8123');

  test('uses ws(s) URL', () {
    final ws = HaWebSocket(
      baseUrl: Uri.parse('https://x'),
      auth: FakeTokens(['good']),
    );
    expect(ws.uri.toString(), 'wss://x/api/websocket');
    final ws2 = HaWebSocket(baseUrl: base, auth: FakeTokens(['good']));
    expect(ws2.uri.toString(), 'ws://ha.local:8123/api/websocket');
  });

  test('handshake then id-correlated commands', () async {
    final server = FakeServer(
      reply: (cmd) => {
        'type': 'result',
        'success': true,
        'result': cmd['type'],
      },
    );
    final ws = HaWebSocket(
      baseUrl: base,
      auth: FakeTokens(['good']),
      connect: server.connect,
    );
    final results = await Future.wait([
      ws.sendCommand({'type': 'a'}),
      ws.sendCommand({'type': 'b'}),
    ]);
    expect(results, ['a', 'b']);
    expect(server.received.map((m) => m['id']), [1, 2]);
    expect(server.channels, hasLength(1));
  });

  test('error result maps to ServiceCallFailed with code', () async {
    final server = FakeServer(
      reply: (_) => {
        'type': 'result',
        'success': false,
        'error': {'code': 'not_found', 'message': 'Entity remote.tv not found'},
      },
    );
    final ws = HaWebSocket(
      baseUrl: base,
      auth: FakeTokens(['good']),
      connect: server.connect,
    );
    await expectLater(
      ws.sendCommand({'type': 'call_service'}),
      throwsA(
        isA<ServiceCallFailed>()
            .having((e) => e.code, 'code', 'not_found')
            .having((e) => e.message, 'message', 'Entity remote.tv not found'),
      ),
    );
  });

  test('auth_invalid refreshes token and reconnects once', () async {
    final server = FakeServer();
    final tokens = FakeTokens(['stale', 'good']);
    final ws = HaWebSocket(
      baseUrl: base,
      auth: tokens,
      connect: server.connect,
    );
    await ws.connect();
    expect(ws.isConnected, isTrue);
    expect(tokens.refreshes, 1);
    expect(server.channels, hasLength(2));
  });

  test('auth_invalid twice fails with InvalidCredentials', () async {
    final server = FakeServer();
    final ws = HaWebSocket(
      baseUrl: base,
      auth: FakeTokens(['bad1', 'bad2']),
      connect: server.connect,
    );
    await expectLater(ws.connect(), throwsA(isA<InvalidCredentials>()));
  });

  test('unreachable server', () async {
    final server = FakeServer()..unreachable = true;
    final ws = HaWebSocket(
      baseUrl: base,
      auth: FakeTokens(['good']),
      connect: server.connect,
    );
    await expectLater(
      ws.sendCommand({'type': 'x'}),
      throwsA(isA<ServerUnreachable>()),
    );
  });

  test('reconnects on demand after drop and sends once', () async {
    final server = FakeServer();
    final ws = HaWebSocket(
      baseUrl: base,
      auth: FakeTokens(['good']),
      connect: server.connect,
    );
    await ws.sendCommand({'type': 'first'});
    server.channels.single.drop();
    await Future<void>.delayed(Duration.zero);
    expect(ws.isConnected, isFalse);
    await ws.sendCommand({'type': 'second'});
    expect(server.channels, hasLength(2));
    expect(server.received.map((m) => m['type']), ['first', 'second']);
  });

  test('drop while waiting fails pending command without resend', () async {
    final server = FakeServer(reply: (_) => {});
    final ws = HaWebSocket(
      baseUrl: base,
      auth: FakeTokens(['good']),
      connect: server.connect,
    );
    await ws.connect();
    final pending = ws.sendCommand({'type': 'press'});
    await Future<void>.delayed(Duration.zero);
    server.channels.single.drop();
    await expectLater(pending, throwsA(isA<ServerUnreachable>()));
    expect(server.received, hasLength(1));
  });

  group('HaApi', () {
    test('config_not_found maps to DashboardNotStored', () async {
      final server = FakeServer(
        reply: (_) => {
          'type': 'result',
          'success': false,
          'error': {'code': 'config_not_found', 'message': 'No config found.'},
        },
      );
      final api = HaApi(
        WebSocketCommandChannel(
          HaWebSocket(
            baseUrl: base,
            auth: FakeTokens(['good']),
            connect: server.connect,
          ),
        ),
      );
      await expectLater(
        api.getLovelaceConfig('remotes'),
        throwsA(isA<DashboardNotStored>()),
      );
      expect(server.received.single, containsPair('url_path', 'remotes'));
    });

    test('callService payload', () async {
      final server = FakeServer();
      final api = HaApi(
        WebSocketCommandChannel(
          HaWebSocket(
            baseUrl: base,
            auth: FakeTokens(['good']),
            connect: server.connect,
          ),
        ),
      );
      await api.callService(
        'remote',
        'send_command',
        data: {'command': 'volume_up'},
        target: {'entity_id': 'remote.tv'},
      );
      final m = server.received.single;
      expect(m['type'], 'call_service');
      expect(m['domain'], 'remote');
      expect(m['service'], 'send_command');
      expect(m['service_data'], {'command': 'volume_up'});
      expect(m['target'], {'entity_id': 'remote.tv'});
    });

    test('listDashboards and friendly names', () async {
      final server = FakeServer(
        reply: (cmd) => switch (cmd['type']) {
          'lovelace/dashboards/list' => {
            'type': 'result',
            'success': true,
            'result': [
              {'url_path': 'dashboard-remotes', 'title': 'Remotes'},
            ],
          },
          _ => {
            'type': 'result',
            'success': true,
            'result': [
              {
                'entity_id': 'remote.tv',
                'attributes': {'friendly_name': 'TV'},
              },
              {
                'entity_id': 'select.input',
                'state': 'USB',
                'attributes': {
                  'options': ['USB', 'Optical'],
                },
              },
            ],
          },
        },
      );
      final api = HaApi(
        WebSocketCommandChannel(
          HaWebSocket(
            baseUrl: base,
            auth: FakeTokens(['good']),
            connect: server.connect,
          ),
        ),
      );
      final d = await api.listDashboards();
      expect(d.single.urlPath, 'dashboard-remotes');
      expect(d.single.title, 'Remotes');
      expect(await api.getFriendlyNames(), {'remote.tv': 'TV'});
      final input = (await api.getStates())['select.input']!;
      expect(input.state, 'USB');
      expect(input.options, ['USB', 'Optical']);
      expect(input.friendlyName, isNull);
    });
  });
}
