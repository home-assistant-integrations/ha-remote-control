import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../ui/app_alert.dart';
import '../../ui/app_button.dart';
import '../../ui/app_progress.dart';
import '../../ui/app_scaffold.dart';
import '../../ui/flutter_ui.dart';
import '../../ui/platform_style.dart';
import 'connection_form.dart';
import 'setup_screen.dart';

/// Edit the connection (re-verified on save) or sign out.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, this.errorMessage});

  /// Shown when the app sends the user here, e.g. after the password was
  /// changed on the server.
  final String? errorMessage;

  static Future<void> open(BuildContext context, {String? errorMessage}) {
    Widget page(BuildContext _) => SettingsScreen(errorMessage: errorMessage);
    return Navigator.of(context).push(
      PlatformStyle.of(context).isCupertino
          ? CupertinoPageRoute<void>(builder: page)
          : MaterialPageRoute<void>(builder: page),
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await AppAlert.confirm(
      context,
      title: 'Sign out?',
      message:
          'The server address, credentials and tokens are removed from '
          'this device.',
      confirmLabel: 'Sign out',
      destructive: true,
    );
    if (!confirmed || !context.mounted) return;
    final navigator = Navigator.of(context);
    await ref.read(configProvider.notifier).signOut();
    navigator.popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(configProvider).value;
    // The form copies its initial values once, so wait for the stored ones.
    if (config == null) {
      return const AppScaffold(
        title: 'Settings',
        body: Center(child: AppProgress()),
      );
    }
    return AppScaffold(
      title: 'Settings',
      body: FormPage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConnectionForm(
              initial: config,
              submitLabel: 'Save',
              initialError: errorMessage,
              onSaved: () => Navigator.of(context).maybePop(),
            ),
            const SizedBox(height: 32),
            AppButton(
              label: 'Sign out',
              variant: AppButtonVariant.plain,
              destructive: true,
              onPressed: () => _signOut(context, ref),
            ),
          ],
        ),
      ),
    );
  }
}
