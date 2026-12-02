import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/app/app.dart';
import 'package:ha_remote_control/core/secure_config_store.dart';
import 'package:ha_remote_control/dashboard/remote_model.dart';
import 'package:ha_remote_control/features/remotes/mdi_icon.dart';
import 'package:ha_remote_control/features/remotes/remote_view.dart';
import 'package:ha_remote_control/features/remotes/remote_button.dart';
import 'package:ha_remote_control/features/remotes/remotes_screen.dart';
import 'package:ha_remote_control/features/setup/settings_screen.dart';
import 'package:ha_remote_control/features/setup/setup_screen.dart';
import 'package:ha_remote_control/ui/flutter_ui.dart';
import 'package:ha_remote_control/ui/platform_style.dart';
import 'package:ha_remote_control/features/remotes/mdi_icon_map.g.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers.dart';

final remotes = [
  Remote(
    name: 'TV',
    path: 'tv',
    root: ColumnNode([btn('Power', icon: 'mdi:power')]),
  ),
  Remote(
    name: 'Receiver',
    path: 'rx',
    root: ColumnNode([btn('Vol +', icon: 'mdi:volume-plus')]),
  ),
  Remote(name: 'Light', path: 'light', root: ColumnNode([btn('Lamp')])),
];

Widget app(PlatformStyle style, {List<Remote>? list}) => testApp(
  style: style,
  store: InMemorySecureConfigStore(config: completeConfig),
  remotes: list ?? remotes,
  home: const RootGate(),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('mdi icon lookup with fallback', () {
    expect(resolveMdiIcon('mdi:volume-plus').codePoint, 0xF075D);
    expect(resolveMdiIcon('mdi:volume-plus').fontPackage, 'flutter_mdi_icons');
    expect(resolveMdiIcon('mdi:volume-plus'), mdiIconMap['volume-plus']!);
    expect(resolveMdiIcon('hass:power'), mdiIconMap['power']!);
    expect(resolveMdiIcon('mdi:does-not-exist'), fallbackButtonIcon);
    expect(resolveMdiIcon(null), fallbackButtonIcon);
    expect(resolveMdiIcon('fas:car'), fallbackButtonIcon);
  });

  for (final style in PlatformStyle.values) {
    group('remotes screen (${style.name})', () {
      testWidgets('swipe changes remote', (tester) async {
        await tester.pumpWidget(app(style));
        await tester.pumpAndSettle();
        expect(find.text('Power'), findsOneWidget);
        await tester.fling(find.byType(PageView), const Offset(-400, 0), 1000);
        await tester.pumpAndSettle();
        expect(find.text('Vol +'), findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('remote-selector')),
            matching: find.text('Receiver'),
          ),
          findsOneWidget,
        );
      });

      testWidgets('select remote by name', (tester) async {
        await tester.pumpWidget(app(style));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('remote-selector')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Light').last);
        await tester.pumpAndSettle();
        expect(find.text('Lamp'), findsOneWidget);
      });

      testWidgets('arrow keys switch remotes', (tester) async {
        await tester.pumpWidget(app(style));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await tester.pumpAndSettle();
        expect(find.text('Vol +'), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.pumpAndSettle();
        expect(find.text('Power'), findsOneWidget);
      });

      testWidgets('settings action opens settings and back works', (
        tester,
      ) async {
        await tester.pumpWidget(app(style));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byIcon(style.isCupertino ? CupertinoIcons.gear : Icons.settings),
        );
        await tester.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsNothing);
        expect(find.byType(RemotesScreen), findsOneWidget);
      });

      testWidgets('sign out clears storage and shows setup', (tester) async {
        final store = InMemorySecureConfigStore(config: completeConfig);
        await tester.pumpWidget(
          testApp(
            style: style,
            store: store,
            remotes: remotes,
            home: const RootGate(),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byIcon(style.isCupertino ? CupertinoIcons.gear : Icons.settings),
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sign out'));
        await tester.tap(find.text('Sign out'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Sign out').last); // confirm in dialog
        await tester.pumpAndSettle();
        expect(find.byType(SetupScreen), findsOneWidget);
        expect((await store.readConfig()).isComplete, isFalse);
      });

      testWidgets('empty dashboard shows empty state', (tester) async {
        await tester.pumpWidget(app(style, list: const []));
        await tester.pumpAndSettle();
        expect(find.textContaining('No remotes found'), findsOneWidget);
      });
    });
  }

  testWidgets('restores last shown remote', (tester) async {
    SharedPreferences.setMockInitialValues({'last_remote': 'Receiver'});
    await tester.pumpWidget(app(PlatformStyle.material));
    await tester.pumpAndSettle();
    expect(find.text('Vol +'), findsOneWidget);
  });

  group('remote rendering', () {
    Widget host(RemoteNode node, {double width = 800}) => testApp(
      style: PlatformStyle.material,
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: SingleChildScrollView(
              child: RemoteNodeView(node: node, onPress: (_, _) {}),
            ),
          ),
        ),
      ),
    );

    testWidgets('icon and name; hidden name shows icon only', (tester) async {
      await tester.pumpWidget(
        host(
          ColumnNode([
            btn('Vol +', icon: 'mdi:volume-plus'),
            btn('Mute', icon: 'mdi:volume-off', showName: false),
          ]),
        ),
      );
      expect(find.text('Vol +'), findsOneWidget);
      expect(find.byIcon(mdiIconMap['volume-plus']!), findsOneWidget);
      expect(find.text('Mute'), findsNothing);
      expect(find.byIcon(mdiIconMap['volume-off']!), findsOneWidget);
    });

    testWidgets('unknown icon falls back', (tester) async {
      await tester.pumpWidget(
        host(ColumnNode([btn('X', icon: 'mdi:nope-nope')])),
      );
      expect(find.byIcon(fallbackButtonIcon), findsOneWidget);
    });

    testWidgets('disabled button for NoAction', (tester) async {
      var pressed = 0;
      await tester.pumpWidget(
        testApp(
          style: PlatformStyle.material,
          home: Scaffold(
            body: RemoteNodeView(
              node: ColumnNode([btn('Info', action: const NoAction())]),
              onPress: (_, _) => pressed++,
            ),
          ),
        ),
      );
      await tester.tap(find.text('Info'));
      expect(pressed, 0);
    });

    testWidgets('buttons are at least 48x48', (tester) async {
      await tester.pumpWidget(
        host(
          GridNode(
            columns: 4,
            children: [for (var i = 0; i < 8; i++) btn('$i')],
          ),
          width: 360,
        ),
      );
      final button = find
          .ancestor(of: find.text('0'), matching: find.byType(ConstrainedBox))
          .first;
      final s = tester.getSize(button);
      expect(s.width, greaterThanOrEqualTo(48));
      expect(s.height, greaterThanOrEqualTo(48));
    });

    for (final style in PlatformStyle.values) {
      testWidgets('heading and centred D-pad fit 360px (${style.name})', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        ButtonNode key(String name, double size) => ButtonNode(
          name: name,
          icon: 'mdi:chevron-up',
          showName: false,
          action: const ToggleAction('switch.x'),
          width: size,
          height: size,
        );
        await tester.pumpWidget(
          testApp(
            style: style,
            store: InMemorySecureConfigStore(config: completeConfig),
            remotes: [
              Remote(
                name: 'Apple TV',
                path: null,
                root: ColumnNode([
                  const HeadingNode('Apple TV Wohnzimmer', icon: 'mdi:apple'),
                  RowNode([key('Up', 64)], centered: true),
                  RowNode([
                    key('Left', 64),
                    key('OK', 80),
                    key('Right', 64),
                  ], centered: true),
                  RowNode([btn('Back'), btn('TV')]),
                ]),
              ),
            ],
            home: const RootGate(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Apple TV Wohnzimmer'), findsOneWidget);

        Finder keyOf(String name) => find.byWidgetPredicate(
          (w) => w is RemoteButton && w.node.name == name,
        );
        expect(tester.getSize(keyOf('Up')).width, 64);
        expect(tester.getSize(keyOf('OK')).width, 80);
        // Centred: OK sits in the middle of the screen.
        final ok = tester.getCenter(keyOf('OK'));
        expect(ok.dx, closeTo(180, 1));
      });
    }

    for (final style in PlatformStyle.values) {
      testWidgets('4-column grid fits 360px without overflow (${style.name})', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(360, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          testApp(
            style: style,
            store: InMemorySecureConfigStore(config: completeConfig),
            remotes: [
              Remote(
                name: 'Grid',
                path: null,
                root: ColumnNode([
                  GridNode(
                    columns: 4,
                    children: [
                      for (var i = 0; i < 12; i++)
                        btn('Button number $i', icon: 'mdi:numeric'),
                    ],
                  ),
                  RowNode([
                    btn('Left'),
                    btn('Center'),
                    btn('Right'),
                    btn('Far right'),
                  ]),
                ]),
              ),
            ],
            home: const RootGate(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (var i = 0; i < 4; i++) {
          final rect = tester.getRect(find.text('Button number $i'));
          expect(rect.right, lessThanOrEqualTo(360));
          expect(rect.left, greaterThanOrEqualTo(0));
        }
      });
    }
  });
}
