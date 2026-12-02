import '../core/errors.dart';
import 'ha_websocket.dart';

class DashboardInfo {
  const DashboardInfo({required this.urlPath, required this.title});

  final String urlPath;
  final String title;
}

/// Minimal interface of the WebSocket used by [HaApi] (eases testing).
abstract interface class CommandChannel {
  Future<dynamic> sendCommand(Map<String, dynamic> command);
}

class WebSocketCommandChannel implements CommandChannel {
  WebSocketCommandChannel(this.socket);

  final HaWebSocket socket;

  @override
  Future<dynamic> sendCommand(Map<String, dynamic> command) =>
      socket.sendCommand(command);
}

/// Typed facade over the Home Assistant WebSocket commands this app uses.
class HaApi {
  HaApi(this.channel);

  final CommandChannel channel;

  /// `lovelace/dashboards/list` (storage dashboards; excludes the default).
  Future<List<DashboardInfo>> listDashboards() async {
    final result = await channel.sendCommand({
      'type': 'lovelace/dashboards/list',
    });
    return [
      for (final d in (result as List? ?? const []))
        if (d is Map && d['url_path'] is String)
          DashboardInfo(
            urlPath: d['url_path'] as String,
            title: (d['title'] as String?) ?? d['url_path'] as String,
          ),
    ];
  }

  /// `lovelace/config` for [urlPath] (`null` = default dashboard).
  ///
  /// Throws [DashboardNotStored] when Home Assistant has no stored config
  /// (`config_not_found`).
  Future<Map<String, dynamic>> getLovelaceConfig(String? urlPath) async {
    try {
      final result = await channel.sendCommand({
        'type': 'lovelace/config',
        'url_path': urlPath,
        'force': false,
      });
      if (result is! Map<String, dynamic>) {
        throw const HaProtocolError('Unexpected dashboard configuration');
      }
      return result;
    } on ServiceCallFailed catch (e) {
      if (e.code == 'config_not_found') throw const DashboardNotStored();
      rethrow;
    }
  }

  /// URLs of the dashboard JavaScript modules from `lovelace/resources`.
  Future<List<String>> listModuleResources() async {
    final result = await channel.sendCommand({'type': 'lovelace/resources'});
    return [
      for (final r in (result as List? ?? const []))
        if (r is Map && r['type'] == 'module' && r['url'] is String)
          r['url'] as String,
    ];
  }

  /// Entity id → current state, from `get_states`.
  Future<Map<String, HaState>> getStates() async {
    final result = await channel.sendCommand({'type': 'get_states'});
    return {
      for (final s in (result as List? ?? const []))
        if (s is Map && s['entity_id'] is String)
          s['entity_id'] as String: HaState(
            entityId: s['entity_id'] as String,
            state: s['state'] is String ? s['state'] as String : '',
            attributes: s['attributes'] is Map
                ? (s['attributes'] as Map).map((k, v) => MapEntry('$k', v))
                : const {},
          ),
    };
  }

  /// Entity id → friendly name from `get_states`.
  Future<Map<String, String>> getFriendlyNames() async => {
    for (final MapEntry(:key, :value) in (await getStates()).entries)
      key: ?value.friendlyName,
  };

  /// `call_service`.
  Future<void> callService(
    String domain,
    String service, {
    Map<String, dynamic> data = const {},
    Map<String, dynamic> target = const {},
  }) async {
    await channel.sendCommand({
      'type': 'call_service',
      'domain': domain,
      'service': service,
      'service_data': data,
      if (target.isNotEmpty) 'target': target,
    });
  }
}

/// One entity's state from `get_states`.
class HaState {
  const HaState({
    required this.entityId,
    required this.state,
    this.attributes = const {},
  });

  final String entityId;
  final String state;
  final Map<String, dynamic> attributes;

  String? get friendlyName {
    final name = attributes['friendly_name'];
    return name is String ? name : null;
  }

  /// `options` of `select`/`input_select` entities; empty otherwise.
  List<String> get options {
    final options = attributes['options'];
    return options is List ? [for (final o in options) '$o'] : const [];
  }
}
