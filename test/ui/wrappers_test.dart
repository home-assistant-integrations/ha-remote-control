import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/ui/app_alert.dart';
import 'package:ha_remote_control/ui/app_button.dart';
import 'package:ha_remote_control/ui/app_menu.dart';
import 'package:ha_remote_control/ui/app_notification.dart';
import 'package:ha_remote_control/ui/app_progress.dart';
import 'package:ha_remote_control/ui/app_scaffold.dart';
import 'package:ha_remote_control/ui/app_shell.dart';
import 'package:ha_remote_control/ui/app_text_field.dart';
import 'package:ha_remote_control/ui/flutter_ui.dart';
import 'package:ha_remote_control/ui/platform_style.dart';

Widget host(PlatformStyle style, Widget child) => PlatformStyleScope(
  style: style,
  child: AppShell(home: child),
);

/// Cupertino *controls* (MaterialApp itself inserts a CupertinoTheme).
bool isCupertinoWidget(Widget w) =>
    w is CupertinoButton ||
    w is CupertinoTextField ||
    w is CupertinoTextFormFieldRow ||
    w is CupertinoActionSheet ||
    w is CupertinoAlertDialog ||
    w is CupertinoNavigationBar ||
    w is CupertinoActivityIndicator;

bool isMaterialButton(Widget w) => w is ButtonStyleButton || w is IconButton;

void main() {
  test('platform mapping: iOS/macOS cupertino, others material', () {
    expect(
      PlatformStyle.forPlatform(TargetPlatform.iOS),
      PlatformStyle.cupertino,
    );
    expect(
      PlatformStyle.forPlatform(TargetPlatform.macOS),
      PlatformStyle.cupertino,
    );
    for (final p in [
      TargetPlatform.android,
      TargetPlatform.windows,
      TargetPlatform.linux,
    ]) {
      expect(PlatformStyle.forPlatform(p), PlatformStyle.material);
    }
  });

  group('cupertino style', () {
    const style = PlatformStyle.cupertino;

    testWidgets('shell is CupertinoApp, scaffold has nav bar', (tester) async {
      await tester.pumpWidget(
        host(
          style,
          AppScaffold(
            title: 'Title',
            actions: [
              AppBarActionSpec(
                icon: Icons.settings,
                label: 'Settings',
                onPressed: () {},
              ),
            ],
            body: const AppProgress(),
          ),
        ),
      );
      expect(find.byType(CupertinoApp), findsOneWidget);
      expect(find.byType(MaterialApp), findsNothing);
      expect(find.byType(CupertinoNavigationBar), findsOneWidget);
      expect(find.byType(CupertinoActivityIndicator), findsOneWidget);
      expect(find.byType(AppBar), findsNothing);
    });

    testWidgets('button and text field are Cupertino', (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(
        host(
          style,
          CupertinoPageScaffold(
            child: Form(
              child: Column(
                children: [
                  AppTextField(controller: controller, label: 'User'),
                  AppButton(label: 'Go', onPressed: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byType(CupertinoButton), findsOneWidget);
      expect(find.byType(CupertinoTextFormFieldRow), findsOneWidget);
      expect(find.byWidgetPredicate(isMaterialButton), findsNothing);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('text field validator sees pre-filled controller text', (
      tester,
    ) async {
      final formKey = GlobalKey<FormState>();
      final controller = TextEditingController(text: 'prefilled');
      String? seen;
      await tester.pumpWidget(
        host(
          style,
          CupertinoPageScaffold(
            child: Form(
              key: formKey,
              child: AppTextField(
                controller: controller,
                label: 'User',
                validator: (v) {
                  seen = v;
                  return null;
                },
              ),
            ),
          ),
        ),
      );
      expect(formKey.currentState!.validate(), isTrue);
      expect(seen, 'prefilled');
    });

    testWidgets('alert is CupertinoAlertDialog and returns choice', (
      tester,
    ) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        host(
          style,
          Builder(
            builder: (c) {
              ctx = c;
              return const CupertinoPageScaffold(child: SizedBox());
            },
          ),
        ),
      );
      final result = AppAlert.confirm(
        ctx,
        title: 'Sign out?',
        confirmLabel: 'Sign out',
        destructive: true,
      );
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoAlertDialog), findsOneWidget);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(await result, isTrue);
    });

    testWidgets('notification is a Cupertino toast, not a SnackBar', (
      tester,
    ) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        host(
          style,
          Builder(
            builder: (c) {
              ctx = c;
              return const CupertinoPageScaffold(child: SizedBox());
            },
          ),
        ),
      );
      AppNotification.error(ctx, 'Boom');
      await tester.pump();
      expect(find.text('Boom'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      await tester.pump(
        AppNotification.duration + const Duration(milliseconds: 50),
      );
      await tester.pump();
      expect(find.text('Boom'), findsNothing);
    });

    testWidgets('menu opens CupertinoActionSheet', (tester) async {
      String? picked;
      await tester.pumpWidget(
        host(
          style,
          CupertinoPageScaffold(
            child: Center(
              child: AppMenu<String>(
                items: const [
                  AppMenuItem(label: 'TV', value: 'tv'),
                  AppMenuItem(label: 'Receiver', value: 'rx'),
                ],
                onSelected: (v) => picked = v,
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoActionSheet), findsOneWidget);
      await tester.tap(find.text('Receiver'));
      await tester.pumpAndSettle();
      expect(picked, 'rx');
    });
  });

  group('material style', () {
    const style = PlatformStyle.material;

    testWidgets('shell is MaterialApp with Material 3 theme', (tester) async {
      await tester.pumpWidget(
        host(
          style,
          AppScaffold(
            title: 'Title',
            actions: [
              AppBarActionSpec(
                icon: Icons.settings,
                label: 'Settings',
                onPressed: () {},
              ),
            ],
            body: const AppProgress(),
          ),
        ),
      );
      expect(find.byType(MaterialApp), findsOneWidget);
      expect(find.byType(CupertinoApp), findsNothing);
      expect(find.byType(AppBar), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      final ctx = tester.element(find.byType(AppProgress));
      expect(Theme.of(ctx).useMaterial3, isTrue);
    });

    testWidgets('button and text field are Material', (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(
        host(
          style,
          Scaffold(
            body: Form(
              child: Column(
                children: [
                  AppTextField(controller: controller, label: 'User'),
                  AppButton(label: 'Go', onPressed: () {}),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.byWidgetPredicate(isCupertinoWidget), findsNothing);
      await tester.tap(find.text('Go'));
    });

    testWidgets('alert is Material dialog and returns choice', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        host(
          style,
          Builder(
            builder: (c) {
              ctx = c;
              return const Scaffold();
            },
          ),
        ),
      );
      final result = AppAlert.confirm(
        ctx,
        title: 'Sign out?',
        confirmLabel: 'Sign out',
      );
      await tester.pumpAndSettle();
      expect(find.byType(CupertinoAlertDialog), findsNothing);
      expect(find.text('Sign out?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await result, isFalse);
    });

    testWidgets('notification is a SnackBar', (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        host(
          style,
          Builder(
            builder: (c) {
              ctx = c;
              return const Scaffold();
            },
          ),
        ),
      );
      AppNotification.error(ctx, 'Boom');
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Boom'), findsOneWidget);
    });

    testWidgets('menu selects value', (tester) async {
      String? picked;
      await tester.pumpWidget(
        host(
          style,
          Scaffold(
            body: Center(
              child: AppMenu<String>(
                items: const [
                  AppMenuItem(label: 'TV', value: 'tv'),
                  AppMenuItem(label: 'Receiver', value: 'rx'),
                ],
                onSelected: (v) => picked = v,
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byWidgetPredicate(isCupertinoWidget), findsNothing);
      await tester.tap(find.text('Receiver').last);
      await tester.pumpAndSettle();
      expect(picked, 'rx');
    });
  });

  group('dark mode', () {
    for (final style in PlatformStyle.values) {
      testWidgets('${style.name} follows platform brightness', (tester) async {
        tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        await tester.pumpWidget(host(style, const AppProgress()));
        final ctx = tester.element(find.byType(AppProgress));
        if (style.isCupertino) {
          expect(CupertinoTheme.brightnessOf(ctx), Brightness.dark);
        } else {
          expect(Theme.of(ctx).brightness, Brightness.dark);
        }
      });
    }
  });
}
