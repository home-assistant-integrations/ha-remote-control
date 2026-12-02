import 'flutter_ui.dart';
import 'platform_style.dart';

/// Centered activity indicator. `adaptive_platform_ui` has no progress
/// widget, so this picks the Cupertino or Material indicator itself.
class AppProgress extends StatelessWidget {
  const AppProgress({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: PlatformStyle.of(context).isCupertino
          ? const CupertinoActivityIndicator(radius: 14)
          : const CircularProgressIndicator(),
    );
  }
}
