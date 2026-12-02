import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ha_remote_control/app/providers.dart';
import 'package:ha_remote_control/core/app_config.dart';
import 'package:ha_remote_control/core/secure_config_store.dart';
import 'package:ha_remote_control/dashboard/remote_model.dart';
import 'package:ha_remote_control/ha/discovery.dart';
import 'package:ha_remote_control/ha/tokens.dart';
import 'package:ha_remote_control/ui/app_shell.dart';
import 'package:ha_remote_control/ui/flutter_ui.dart';
import 'package:ha_remote_control/ui/platform_style.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

const completeConfig = AppConfig(
  serverUrl: 'http://ha.local:8123',
  username: 'u',
  password: 'pw',
  dashboardName: 'remotes',
);

class FakeVerifier extends ConnectionVerifier {
  FakeVerifier({this.error})
    : super(
        httpClient: http.Client(),
        channelFactory: (uri) => WebSocketChannel.connect(uri),
      );

  final Object? error;
  final verified = <AppConfig>[];

  @override
  Future<HaTokens> verify(AppConfig config) async {
    verified.add(config);
    if (error != null) throw error!;
    return HaTokens(
      accessToken: 'a',
      refreshToken: 'r',
      expiresAt: DateTime.utc(2100),
    );
  }
}

/// Discovery driven by the test: [emit] publishes the current list,
/// [fail] reports browsing as unavailable.
class FakeDiscovery implements HaDiscovery {
  final _controller = StreamController<List<DiscoveredServer>>.broadcast();
  int listeners = 0;

  void emit(List<DiscoveredServer> servers) => _controller.add(servers);
  void fail(Object error) => _controller.addError(error);

  @override
  Stream<List<DiscoveredServer>> browse() {
    listeners++;
    return _controller.stream;
  }
}

class FakeRemotes extends RemotesController {
  FakeRemotes(this.remotes);
  final List<Remote> remotes;

  @override
  Future<List<Remote>> build() async => remotes;
}

/// Pumps [home] inside the app shell with the given [style] and overrides.
Widget testApp({
  required PlatformStyle style,
  required Widget home,
  SecureConfigStore? store,
  ConnectionVerifier? verifier,
  List<Remote>? remotes,
  HaDiscovery? discovery,
}) {
  return ProviderScope(
    overrides: [
      secureStoreProvider.overrideWithValue(
        store ?? InMemorySecureConfigStore(),
      ),
      if (verifier != null)
        connectionVerifierProvider.overrideWithValue(verifier),
      haDiscoveryProvider.overrideWithValue(discovery ?? FakeDiscovery()),
      if (remotes != null)
        remotesProvider.overrideWith(() => FakeRemotes(remotes)),
    ],
    child: PlatformStyleScope(
      style: style,
      child: AppShell(home: home),
    ),
  );
}

ButtonNode btn(
  String name, {
  String? icon,
  bool showName = true,
  ButtonAction action = const ToggleAction('switch.x'),
  bool repeat = false,
}) => ButtonNode(
  name: name,
  icon: icon,
  showName: showName,
  action: action,
  holdRepeats: repeat,
);
