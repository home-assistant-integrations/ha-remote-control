import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/errors.dart';
import '../features/remotes/remotes_screen.dart';
import '../features/setup/setup_screen.dart';
import '../ui/app_progress.dart';
import '../ui/app_scaffold.dart';
import '../ui/app_shell.dart';
import '../ui/flutter_ui.dart';
import 'providers.dart';

class HaRemoteApp extends StatelessWidget {
  const HaRemoteApp({super.key});

  @override
  Widget build(BuildContext context) => const AppShell(home: RootGate());
}

/// Shows setup until a complete configuration is stored, then the remotes.
class RootGate extends ConsumerWidget {
  const RootGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(configProvider);
    if (config.hasError) {
      final error = config.error;
      return AppScaffold(
        title: 'HA Remote',
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              error is AppException
                  ? error.message
                  : 'Unexpected error: $error',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final value = config.value;
    if (value == null) {
      return const AppScaffold(title: 'HA Remote', body: AppProgress());
    }
    return value.isComplete
        ? const RemotesScreen()
        : SetupScreen(initial: value);
  }
}
