import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/app/app.dart';
import 'package:ha_remote_control/core/app_config.dart';
import 'package:ha_remote_control/core/errors.dart';
import 'package:ha_remote_control/core/secure_config_store.dart';
import 'package:ha_remote_control/features/remotes/remotes_screen.dart';
import 'package:ha_remote_control/features/setup/connection_form.dart';
import 'package:ha_remote_control/features/setup/settings_screen.dart';
import 'package:ha_remote_control/features/setup/setup_screen.dart';
import 'package:ha_remote_control/ha/discovery.dart';
import 'package:ha_remote_control/ui/flutter_ui.dart';
import 'package:ha_remote_control/ui/platform_style.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

Finder field(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == 'AppTextField',
  ),
);

Future<void> enter(WidgetTester tester, String label, String text) async {
  await tester.enterText(
    find.descendant(of: field(label), matching: find.byType(EditableText)),
    text,
  );
  await tester.pump();
}

const home = DiscoveredServer(
  id: 'u1',
  name: 'Home',
  url: 'http://192.168.1.5:8123',
);
const cabin = DiscoveredServer(
  id: 'u2',
  name: 'Cabin',
  url: 'https://cabin.example.com',
);

String label(DiscoveredServer s) => '${s.name} — ${s.url}';

/// Text currently shown as the picker's selection.
String pickerText(WidgetTester tester) {
  final picker = find.byKey(const Key('server-picker'));
  final fields = find.descendant(of: picker, matching: find.byType(TextField));
  if (fields.evaluate().isNotEmpty) {
    final field = tester.widget<TextField>(fields.first);
    final text = field.controller!.text;
    return text.isNotEmpty ? text : field.decoration?.hintText ?? '';
  }
  // Cupertino: the label above, then the selection (or placeholder).
  final texts = find.descendant(of: picker, matching: find.byType(Text));
  return tester.widgetList<Text>(texts).last.data ?? '';
}

/// Opens the server picker and chooses [option].
Future<void> pick(WidgetTester tester, String option) async {
  await tester.tap(find.byKey(const Key('server-picker')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> fillCredentials(WidgetTester tester, {String pw = 'pw'}) async {
  await enter(tester, 'User name', 'u');
  await enter(tester, 'Password', pw);
  await enter(tester, 'Dashboard', 'remotes');
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final style in PlatformStyle.values) {
    group('setup form (${style.name})', () {
      testWidgets('empty fields show errors and nothing is verified', (
        tester,
      ) async {
        final verifier = FakeVerifier();
        await tester.pumpWidget(
          testApp(
            style: style,
            verifier: verifier,
            home: const SetupScreen(initial: AppConfig.empty),
          ),
        );
        await tester.tap(find.text('Connect'));
        await tester.pumpAndSettle();
        expect(find.text('Select a Home Assistant server'), findsOneWidget);
        expect(find.text('User name is required'), findsOneWidget);
        expect(find.text('Password is required'), findsOneWidget);
        expect(find.text('Dashboard is required'), findsOneWidget);
        expect(verifier.verified, isEmpty);
      });

      testWidgets('http address shows warning, https does not', (tester) async {
        await tester.pumpWidget(
          testApp(
            style: style,
            home: const SetupScreen(initial: AppConfig.empty),
          ),
        );
        await pick(tester, 'Enter address manually…');
        await enter(tester, 'Home Assistant address', 'homeassistant.local');
        expect(find.byKey(const Key('http-warning')), findsOneWidget);
        await enter(tester, 'Home Assistant address', 'https://ha.example.com');
        expect(find.byKey(const Key('http-warning')), findsNothing);
      });

      testWidgets('failed verification shows message and saves nothing', (
        tester,
      ) async {
        final store = InMemorySecureConfigStore();
        await tester.pumpWidget(
          testApp(
            style: style,
            store: store,
            verifier: FakeVerifier(error: const InvalidCredentials()),
            home: const SetupScreen(initial: AppConfig.empty),
          ),
        );
        await pick(tester, 'Enter address manually…');
        await enter(tester, 'Home Assistant address', 'homeassistant.local');
        await fillCredentials(tester, pw: 'bad');
        await tester.tap(find.text('Connect'));
        await tester.pumpAndSettle();
        expect(find.text('Invalid user name or password'), findsOneWidget);
        expect(await store.readConfig(), AppConfig.empty);
      });

      testWidgets('first discovered server is auto-selected and used', (
        tester,
      ) async {
        final discovery = FakeDiscovery();
        final verifier = FakeVerifier();
        await tester.pumpWidget(
          testApp(
            style: style,
            discovery: discovery,
            verifier: verifier,
            home: const SetupScreen(initial: AppConfig.empty),
          ),
        );
        expect(pickerText(tester), contains('Searching'));
        discovery.emit([home]);
        await tester.pump();
        expect(pickerText(tester), label(home));
        expect(find.byKey(const Key('http-warning')), findsOneWidget);

        // A later instance does not change the selection.
        discovery.emit([home, cabin]);
        await tester.pump();
        expect(pickerText(tester), label(home));

        await fillCredentials(tester);
        await tester.tap(find.text('Connect'));
        await tester.pumpAndSettle();
        expect(verifier.verified.single.serverUrl, home.url);
      });

      testWidgets('user can pick another discovered server', (tester) async {
        final discovery = FakeDiscovery();
        final verifier = FakeVerifier();
        await tester.pumpWidget(
          testApp(
            style: style,
            discovery: discovery,
            verifier: verifier,
            home: const SetupScreen(initial: AppConfig.empty),
          ),
        );
        discovery.emit([home, cabin]);
        await tester.pump();
        await pick(tester, label(cabin));
        expect(pickerText(tester), label(cabin));
        expect(find.byKey(const Key('http-warning')), findsNothing);

        await fillCredentials(tester);
        await tester.tap(find.text('Connect'));
        await tester.pumpAndSettle();
        expect(verifier.verified.single.serverUrl, cabin.url);
      });

      testWidgets('manual entry validates the address', (tester) async {
        final verifier = FakeVerifier();
        await tester.pumpWidget(
          testApp(
            style: style,
            verifier: verifier,
            home: const SetupScreen(initial: AppConfig.empty),
          ),
        );
        expect(find.text('Home Assistant address'), findsNothing);
        await pick(tester, 'Enter address manually…');
        await fillCredentials(tester);
        await tester.tap(find.text('Connect'));
        await tester.pumpAndSettle();
        expect(find.text('Server address is required'), findsOneWidget);
        expect(verifier.verified, isEmpty);
      });

      testWidgets('nothing found after timeout shows a hint', (tester) async {
        await tester.pumpWidget(
          testApp(
            style: style,
            home: const SetupScreen(initial: AppConfig.empty),
          ),
        );
        expect(find.byKey(const Key('discovery-hint')), findsNothing);
        await tester.pump(discoverySearchTimeout + const Duration(seconds: 1));
        expect(
          find.text('No Home Assistant server found on this network.'),
          findsOneWidget,
        );
      });

      testWidgets('discovery failure falls back to manual entry', (
        tester,
      ) async {
        final discovery = FakeDiscovery();
        await tester.pumpWidget(
          testApp(
            style: style,
            discovery: discovery,
            home: const SetupScreen(initial: AppConfig.empty),
          ),
        );
        discovery.fail(const DiscoveryUnavailable());
        await tester.pump();
        expect(find.text(const DiscoveryUnavailable().message), findsOneWidget);
        expect(find.text('Home Assistant address'), findsOneWidget);
      });
    });
  }

  testWidgets('settings lists the stored server first and keeps it selected', (
    tester,
  ) async {
    final discovery = FakeDiscovery();
    await tester.pumpWidget(
      testApp(
        style: PlatformStyle.material,
        discovery: discovery,
        store: InMemorySecureConfigStore(config: completeConfig),
        home: const SettingsScreen(),
      ),
    );
    await tester.pumpAndSettle();
    discovery.emit([home]);
    await tester.pump();
    expect(pickerText(tester), completeConfig.serverUrl);

    await tester.tap(find.byKey(const Key('server-picker')));
    await tester.pumpAndSettle();
    final entries = tester
        .widget<DropdownMenu<String>>(find.byType(DropdownMenu<String>))
        .dropdownMenuEntries
        .map((e) => e.label)
        .toList();
    expect(entries, [
      completeConfig.serverUrl,
      label(home),
      'Enter address manually…',
    ]);
  });

  testWidgets('first launch shows setup; success saves and shows remotes', (
    tester,
  ) async {
    final store = InMemorySecureConfigStore();
    final verifier = FakeVerifier();
    await tester.pumpWidget(
      testApp(
        style: PlatformStyle.material,
        store: store,
        verifier: verifier,
        remotes: [],
        home: const RootGate(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SetupScreen), findsOneWidget);

    await pick(tester, 'Enter address manually…');
    await enter(tester, 'Home Assistant address', 'homeassistant.local');
    await enter(tester, 'User name', 'u');
    await enter(tester, 'Password', 'pw');
    await enter(tester, 'Dashboard', 'Remotes');
    await tester.tap(find.text('Connect'));
    await tester.pumpAndSettle();

    expect(
      verifier.verified.single.serverUrl,
      'http://homeassistant.local:8123',
    );
    final saved = await store.readConfig();
    expect(saved.isComplete, isTrue);
    expect(saved.password, 'pw');
    expect(store.tokens, isNotNull);
    expect(find.byType(RemotesScreen), findsOneWidget);
  });

  testWidgets('partial configuration pre-fills setup', (tester) async {
    await tester.pumpWidget(
      testApp(
        style: PlatformStyle.cupertino,
        store: InMemorySecureConfigStore(
          config: const AppConfig(
            serverUrl: 'http://ha.local:8123',
            username: 'me',
          ),
        ),
        home: const RootGate(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SetupScreen), findsOneWidget);
    expect(find.text('http://ha.local:8123'), findsOneWidget);
    expect(find.text('me'), findsOneWidget);
  });

  testWidgets('complete configuration skips setup', (tester) async {
    await tester.pumpWidget(
      testApp(
        style: PlatformStyle.material,
        store: InMemorySecureConfigStore(config: completeConfig),
        remotes: [],
        home: const RootGate(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SetupScreen), findsNothing);
    expect(find.byType(RemotesScreen), findsOneWidget);
  });
}
