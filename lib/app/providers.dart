import 'dart:convert' show utf8;
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import '../core/app_config.dart';
import '../core/bonsoir_discovery.dart';
import '../core/secure_config_store.dart';
import '../dashboard/remote_model.dart';
import '../dashboard/remotes_repository.dart';
import '../ha/auth_client.dart';
import '../ha/auth_session.dart';
import '../ha/discovery.dart';
import '../ha/ha_api.dart';
import '../ha/ha_websocket.dart';
import '../ha/tokens.dart';
import 'command_executor.dart';

/// Never retry automatically: failures (bad credentials, unreachable
/// server) are shown to the user, who retries explicitly.
Duration? _noRetry(int _, Object _) => null;

final secureStoreProvider = Provider<SecureConfigStore>(
  (ref) => FlutterSecureConfigStore(),
);

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

final channelFactoryProvider = Provider<ChannelFactory>(
  (ref) => WebSocketChannel.connect,
);

/// Stored configuration; `save` and `signOut` update it.
class ConfigController extends AsyncNotifier<AppConfig> {
  @override
  Future<AppConfig> build() => ref.watch(secureStoreProvider).readConfig();

  /// Persists a verified configuration together with its tokens.
  Future<void> save(AppConfig config, HaTokens tokens) async {
    final store = ref.read(secureStoreProvider);
    await store.writeConfig(config);
    await store.writeTokens(tokens);
    state = AsyncData(config);
  }

  /// Deletes configuration, credentials and tokens.
  Future<void> signOut() async {
    await ref.read(secureStoreProvider).clearAll();
    state = const AsyncData(AppConfig.empty);
  }
}

final configProvider = AsyncNotifierProvider<ConfigController, AppConfig>(
  ConfigController.new,
  retry: _noRetry,
);

/// Live connection objects for a complete configuration.
class HaConnection {
  HaConnection({
    required this.config,
    required this.auth,
    required this.socket,
    required this.api,
    required this.httpClient,
  });

  final AppConfig config;
  final AuthSession auth;
  final HaWebSocket socket;
  final HaApi api;
  final http.Client httpClient;

  late final RemotesRepository repository = RemotesRepository(
    api,
    fetchResource: (url) => fetchResource(httpClient, config.serverUri, url),
    localeTag: PlatformDispatcher.instance.locale.toLanguageTag(),
  );

  Future<void> close() => socket.close();
}

final connectionProvider = Provider<HaConnection?>((ref) {
  final config = ref.watch(configProvider).value;
  if (config == null || !config.isComplete) return null;

  final auth = AuthSession(
    client: AuthClient(
      baseUrl: config.serverUri,
      httpClient: ref.watch(httpClientProvider),
    ),
    store: ref.watch(secureStoreProvider),
    username: config.username,
    password: config.password,
  );
  final socket = HaWebSocket(
    baseUrl: config.serverUri,
    auth: auth,
    connect: ref.watch(channelFactoryProvider),
  );
  final connection = HaConnection(
    config: config,
    auth: auth,
    socket: socket,
    api: HaApi(WebSocketCommandChannel(socket)),
    httpClient: ref.watch(httpClientProvider),
  );
  ref.onDispose(connection.close);
  return connection;
});

/// Downloads a dashboard resource such as `/local/i18n-card.js` (served
/// without authentication); `null` on any failure.
Future<String?> fetchResource(
  http.Client client,
  Uri server,
  String url,
) async {
  try {
    final response = await client
        .get(server.resolve(url))
        .timeout(const Duration(seconds: 5));
    if (response.statusCode != 200) return null;
    // `body` would assume latin1 when the server sends no charset.
    return utf8.decode(response.bodyBytes, allowMalformed: true);
  } on Object {
    return null;
  }
}

/// Remotes of the configured dashboard.
class RemotesController extends AsyncNotifier<List<Remote>> {
  @override
  Future<List<Remote>> build() async {
    final connection = ref.watch(connectionProvider);
    if (connection == null) return const [];
    return connection.repository.load(connection.config.dashboardName);
  }

  Future<void> reload() async {
    ref.invalidateSelf();
    try {
      await future;
    } on Object {
      // Error is exposed through `state`.
    }
  }
}

final remotesProvider = AsyncNotifierProvider<RemotesController, List<Remote>>(
  RemotesController.new,
  retry: _noRetry,
);

final commandExecutorProvider = Provider<CommandExecutor?>((ref) {
  final connection = ref.watch(connectionProvider);
  return connection == null ? null : CommandExecutor(connection.api);
});

/// Checks a configuration before it is saved.
class ConnectionVerifier {
  ConnectionVerifier({required this.httpClient, required this.channelFactory});

  final http.Client httpClient;
  final ChannelFactory channelFactory;

  /// Logs in and loads the dashboard; returns the tokens to persist.
  /// Throws the typed errors from `core/errors.dart`.
  Future<HaTokens> verify(AppConfig config) async {
    final client = AuthClient(
      baseUrl: config.serverUri,
      httpClient: httpClient,
    );
    final tokens = await client.login(config.username, config.password);
    final memory = InMemorySecureConfigStore(tokens: tokens);
    final socket = HaWebSocket(
      baseUrl: config.serverUri,
      connect: channelFactory,
      auth: AuthSession(
        client: client,
        store: memory,
        username: config.username,
        password: config.password,
      ),
    );
    try {
      await RemotesRepository(HaApi(WebSocketCommandChannel(socket)))
          .load(config.dashboardName);
    } finally {
      await socket.close();
    }
    return memory.tokens ?? tokens;
  }
}

final connectionVerifierProvider = Provider<ConnectionVerifier>(
  (ref) => ConnectionVerifier(
    httpClient: ref.watch(httpClientProvider),
    channelFactory: ref.watch(channelFactoryProvider),
  ),
);

final haDiscoveryProvider = Provider<HaDiscovery>(
  (ref) => const BonsoirHaDiscovery(),
);

/// Home Assistant instances on the local network. Auto-disposed, so the
/// network is browsed only while a screen watches it.
final discoveredServersProvider =
    StreamProvider.autoDispose<List<DiscoveredServer>>(
      (ref) => ref.watch(haDiscoveryProvider).browse(),
      retry: _noRetry,
    );
