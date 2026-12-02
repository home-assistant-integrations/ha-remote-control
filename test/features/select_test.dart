import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/app/app.dart';
import 'package:ha_remote_control/app/command_executor.dart';
import 'package:ha_remote_control/app/providers.dart';
import 'package:ha_remote_control/core/errors.dart';
import 'package:ha_remote_control/core/secure_config_store.dart';
import 'package:ha_remote_control/dashboard/remote_model.dart';
import 'package:ha_remote_control/ha/ha_api.dart';
import 'package:ha_remote_control/ui/app_shell.dart';
import 'package:ha_remote_control/ui/flutter_ui.dart';
import 'package:ha_remote_control/ui/platform_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'command_test.dart' show RecordingChannel;
import 'helpers.dart';

const input = SelectNode(
  name: 'Input',
  icon: 'mdi:import',
  entityId: 'select.dmp_input',
  options: ['USB', 'Optical', 'Coax'],
  current: 'USB',
);

Widget app(
  PlatformStyle style,
  CommandChannel channel,
  SelectNode node,
) => ProviderScope(
  overrides: [
    secureStoreProvider.overrideWithValue(
      InMemorySecureConfigStore(config: completeConfig),
    ),
    remotesProvider.overrideWith(
      () => FakeRemotes([
        Remote(name: 'DMP', path: 'dmp', root: ColumnNode([node, btn('Mute')])),
      ]),
    ),
    commandExecutorProvider.overrideWithValue(CommandExecutor(HaApi(channel))),
  ],
  child: PlatformStyleScope(
    style: style,
    child: const AppShell(home: RootGate()),
  ),
);

/// Opens the selector currently showing [current] and picks [option].
Future<void> pick(
  WidgetTester tester,
  PlatformStyle style,
  String current,
  String option,
) async {
  if (style.isCupertino) {
    await tester.tap(find.text(current));
  } else {
    await tester.tap(find.byType(DropdownMenu<String>));
  }
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

/// Text the selector shows as its value.
String shown(WidgetTester tester, PlatformStyle style) => style.isCupertino
    ? ([
        'USB',
        'Optical',
        'Coax',
      ].firstWhere((o) => find.text(o).evaluate().isNotEmpty))
    : tester.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final style in PlatformStyle.values) {
    testWidgets('choosing an option sends select_option (${style.name})', (
      tester,
    ) async {
      final ch = RecordingChannel();
      await tester.pumpWidget(app(style, ch, input));
      await tester.pumpAndSettle();
      expect(find.text('Input'), findsOneWidget);
      expect(shown(tester, style), 'USB');

      await pick(tester, style, 'USB', 'Optical');
      expect(ch.sent.single, {
        'type': 'call_service',
        'domain': 'select',
        'service': 'select_option',
        'service_data': {'option': 'Optical'},
        'target': {'entity_id': 'select.dmp_input'},
      });
      expect(shown(tester, style), 'Optical');
    });

    testWidgets('failed choice reverts and shows error (${style.name})', (
      tester,
    ) async {
      final ch = RecordingChannel(error: const ServiceCallFailed('Bad option'));
      await tester.pumpWidget(app(style, ch, input));
      await tester.pumpAndSettle();

      await pick(tester, style, 'USB', 'Coax');
      expect(ch.sent, hasLength(1));
      expect(shown(tester, style), 'USB');
      expect(find.text('Input: Bad option'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('unknown current option shows a hint (${style.name})', (
      tester,
    ) async {
      final ch = RecordingChannel();
      await tester.pumpWidget(
        app(
          style,
          ch,
          const SelectNode(
            name: 'Input',
            entityId: 'select.dmp_input',
            options: ['USB', 'Optical', 'Coax'],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Select…'), findsOneWidget);
      await pick(tester, style, 'Select…', 'Coax');
      expect(ch.sent.single['service_data'], {'option': 'Coax'});
    });

    testWidgets('selector without state is disabled (${style.name})', (
      tester,
    ) async {
      final ch = RecordingChannel();
      await tester.pumpWidget(
        app(
          style,
          ch,
          const SelectNode(name: 'Output', entityId: 'select.dmp_output'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Unavailable'), findsOneWidget);
      await tester.tap(find.text('Unavailable'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoActionSheet), findsNothing);
      expect(ch.sent, isEmpty);
    });
  }
}
