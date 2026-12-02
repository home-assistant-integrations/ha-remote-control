import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/app/command_executor.dart';
import 'package:ha_remote_control/app/providers.dart';
import 'package:ha_remote_control/core/errors.dart';
import 'package:ha_remote_control/core/secure_config_store.dart';
import 'package:ha_remote_control/dashboard/remote_model.dart';
import 'package:ha_remote_control/features/remotes/remote_button.dart';
import 'package:ha_remote_control/ha/ha_api.dart';
import 'package:ha_remote_control/app/app.dart';
import 'package:ha_remote_control/ui/flutter_ui.dart';
import 'package:ha_remote_control/ui/platform_style.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ha_remote_control/ui/app_shell.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

class RecordingChannel implements CommandChannel {
  RecordingChannel({this.delays = const [], this.error});
  final List<Duration> delays;
  final Object? error;
  final sent = <Map<String, dynamic>>[];
  final completed = <int>[];

  @override
  Future<dynamic> sendCommand(Map<String, dynamic> command) async {
    final i = sent.length;
    sent.add(command);
    if (i < delays.length) await Future<void>.delayed(delays[i]);
    if (error != null) throw error!;
    completed.add(i);
    return null;
  }
}

const volUp = ServiceAction(
  domain: 'remote',
  service: 'send_command',
  target: {'entity_id': 'remote.tv'},
  data: {'command': 'volume_up'},
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('CommandExecutor', () {
    test('send_command payload', () async {
      final ch = RecordingChannel();
      await CommandExecutor(HaApi(ch)).execute(volUp);
      expect(ch.sent.single, {
        'type': 'call_service',
        'domain': 'remote',
        'service': 'send_command',
        'service_data': {'command': 'volume_up'},
        'target': {'entity_id': 'remote.tv'},
      });
    });

    test('toggle payload', () async {
      final ch = RecordingChannel();
      await CommandExecutor(HaApi(ch))
          .execute(const ToggleAction('switch.amp'));
      expect(ch.sent.single['domain'], 'homeassistant');
      expect(ch.sent.single['service'], 'toggle');
      expect(ch.sent.single['target'], {'entity_id': 'switch.amp'});
    });

    test('NoAction sends nothing', () async {
      final ch = RecordingChannel();
      await CommandExecutor(HaApi(ch)).execute(const NoAction());
      expect(ch.sent, isEmpty);
    });

    test('rapid presses are sent and completed in order', () async {
      final ch = RecordingChannel(
        delays: const [
          Duration(milliseconds: 30),
          Duration(milliseconds: 1),
          Duration(milliseconds: 10),
        ],
      );
      final ex = CommandExecutor(HaApi(ch));
      await Future.wait([for (var i = 0; i < 5; i++) ex.execute(volUp)]);
      expect(ch.sent, hasLength(5));
      expect(ch.completed, [0, 1, 2, 3, 4]);
    });

    test('a failed press does not block the queue', () async {
      final ex = CommandExecutor(HaApi(_FailsFirst()));
      final first = ex.execute(volUp);
      final second = ex.execute(volUp);
      await expectLater(first, throwsA(isA<ServiceCallFailed>()));
      await second;
    });
  });

  group('RemoteButton hold-to-repeat', () {
    Widget host(ButtonNode node, VoidCallback onTrigger) => PlatformStyleScope(
      style: PlatformStyle.material,
      child: AppShell(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 120,
              child: RemoteButton(node: node, onTrigger: onTrigger),
            ),
          ),
        ),
      ),
    );

    testWidgets('tap triggers once', (tester) async {
      var count = 0;
      await tester.pumpWidget(
        host(btn('Vol +', action: volUp, repeat: true), () => count++),
      );
      await tester.tap(find.text('Vol +'));
      await tester.pump(const Duration(seconds: 1));
      expect(count, 1);
    });

    testWidgets('hold repeats after 500 ms every 250 ms until release', (
      tester,
    ) async {
      var count = 0;
      await tester.pumpWidget(
        host(btn('Vol +', action: volUp, repeat: true), () => count++),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Vol +')),
      );
      await tester.pump(const Duration(milliseconds: 400));
      expect(count, 0);
      await tester.pump(const Duration(milliseconds: 150)); // 550 ms: first
      expect(count, 1);
      await tester.pump(const Duration(milliseconds: 250)); // 800
      await tester.pump(const Duration(milliseconds: 250)); // 1050
      await tester.pump(const Duration(milliseconds: 250)); // 1300
      expect(count, 4);
      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
      expect(count, 4);
    });

    testWidgets('long press sends the hold action once, not the tap', (
      tester,
    ) async {
      var taps = 0;
      var holds = 0;
      const node = ButtonNode(
        name: 'Back',
        action: ServiceAction(domain: 'button', service: 'press'),
        holdAction: ServiceAction(
          domain: 'button',
          service: 'press',
          target: {'entity_id': 'button.back_long_press'},
        ),
      );
      await tester.pumpWidget(
        PlatformStyleScope(
          style: PlatformStyle.material,
          child: AppShell(
            home: Scaffold(
              body: Center(
                child: SizedBox(
                  width: 120,
                  child: RemoteButton(
                    node: node,
                    onTrigger: () => taps++,
                    onHold: () => holds++,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Back')),
      );
      await tester.pump(const Duration(milliseconds: 1500));
      await gesture.up();
      await tester.pump(const Duration(seconds: 1));
      expect(holds, 1);
      expect(taps, 0);

      await tester.tap(find.text('Back'));
      await tester.pump(const Duration(seconds: 1));
      expect(taps, 1);
      expect(holds, 1);
    });

    testWidgets('non-repeating button does not repeat on hold', (tester) async {
      var count = 0;
      await tester.pumpWidget(host(btn('Power', action: volUp), () => count++));
      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Power')),
      );
      await tester.pump(const Duration(seconds: 2));
      await gesture.up();
      await tester.pump();
      expect(count, lessThanOrEqualTo(1));
    });
  });

  for (final style in PlatformStyle.values) {
    testWidgets(
      'press sends command and shows error notification (${style.name})',
      (tester) async {
        final ch = RecordingChannel(
          error: const ServiceCallFailed('Entity remote.tv not found'),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              secureStoreProvider.overrideWithValue(
                InMemorySecureConfigStore(config: completeConfig),
              ),
              remotesProvider.overrideWith(
                () => FakeRemotes([
                  Remote(
                    name: 'TV',
                    path: 'tv',
                    root: ColumnNode([btn('Vol +', action: volUp)]),
                  ),
                ]),
              ),
              commandExecutorProvider.overrideWithValue(
                CommandExecutor(HaApi(ch)),
              ),
            ],
            child: PlatformStyleScope(
              style: style,
              child: const AppShell(home: RootGate()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Vol +'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(ch.sent.single['service_data'], {'command': 'volume_up'});
        expect(find.text('Vol +: Entity remote.tv not found'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      },
    );
  }
}

class _FailsFirst implements CommandChannel {
  bool _first = true;

  @override
  Future<dynamic> sendCommand(Map<String, dynamic> command) async {
    final fail = _first;
    _first = false;
    if (fail) throw const ServiceCallFailed('boom');
    return null;
  }
}
