import '../../core/app_config.dart';
import '../../ui/app_scaffold.dart';
import '../../ui/flutter_ui.dart';
import 'connection_form.dart';

/// First-run setup. Saving switches the app to the remotes (via RootGate).
class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key, required this.initial});

  final AppConfig initial;

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      title: 'Connect to Home Assistant',
      body: FormPage(
        child: ConnectionForm(initial: initial, submitLabel: 'Connect'),
      ),
    );
  }
}

/// Scrollable, width-limited form page.
class FormPage extends StatelessWidget {
  const FormPage({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: child,
        ),
      ),
    );
  }
}
