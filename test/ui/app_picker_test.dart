import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/ui/app_picker.dart';
import 'package:ha_remote_control/ui/app_shell.dart';
import 'package:ha_remote_control/ui/flutter_ui.dart';
import 'package:ha_remote_control/ui/platform_style.dart';

const items = [
  AppPickerItem(label: 'Home', value: 'a'),
  AppPickerItem(label: 'Cabin', value: 'b'),
];

/// Hosts a picker whose value the test can change from outside.
class _Host extends StatefulWidget {
  const _Host({required this.style});

  final PlatformStyle style;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  String? value;
  final picked = <String>[];

  void set(String? v) => setState(() => value = v);

  @override
  Widget build(BuildContext context) => PlatformStyleScope(
    style: widget.style,
    child: AppShell(
      home: Builder(
        // Material needs a Material ancestor (AppScaffold in the app).
        builder: (context) => Material(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Align(
              alignment: Alignment.topCenter,
              child: AppPicker<String>(
                label: 'Server',
                placeholder: 'Searching…',
                items: items,
                value: value,
                onChanged: (v) {
                  picked.add(v);
                  set(v);
                },
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('material: DropdownMenu, shows selection, follows value', (
    tester,
  ) async {
    await tester.pumpWidget(const _Host(style: PlatformStyle.material));
    expect(find.byType(DropdownMenu<String>), findsOneWidget);

    final state = tester.state<_HostState>(find.byType(_Host));
    state.set('a');
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'Home');

    await tester.tap(find.byType(DropdownMenu<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cabin').last);
    await tester.pumpAndSettle();
    expect(state.picked, ['b']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'Cabin',
    );
  });

  testWidgets('cupertino: row opens action sheet, picks value', (tester) async {
    await tester.pumpWidget(const _Host(style: PlatformStyle.cupertino));
    expect(find.byType(DropdownMenu<String>), findsNothing);
    expect(find.text('Searching…'), findsOneWidget);

    final state = tester.state<_HostState>(find.byType(_Host));
    state.set('a');
    await tester.pump();
    expect(find.text('Home'), findsOneWidget);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    expect(find.byType(CupertinoActionSheet), findsOneWidget);
    await tester.tap(find.text('Cabin'));
    await tester.pumpAndSettle();
    expect(state.picked, ['b']);
    expect(find.byType(CupertinoActionSheet), findsNothing);
    expect(find.text('Cabin'), findsOneWidget);
  });
}
