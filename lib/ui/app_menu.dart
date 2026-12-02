import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';

import 'flutter_ui.dart';
import 'platform_style.dart';

class AppMenuItem<T> {
  const AppMenuItem({
    required this.label,
    required this.value,
    this.selected = false,
  });

  final String label;
  final T value;
  final bool selected;
}

/// Tapping [child] opens a platform-styled menu of [items].
class AppMenu<T> extends StatelessWidget {
  const AppMenu({
    super.key,
    required this.items,
    required this.onSelected,
    required this.child,
    this.title,
  });

  final List<AppMenuItem<T>> items;
  final ValueChanged<T> onSelected;
  final Widget child;

  /// Title of the Cupertino action sheet (macOS).
  final String? title;

  @override
  Widget build(BuildContext context) {
    final style = PlatformStyle.of(context);

    // `AdaptivePopupMenuButton.widget` only renders a Material menu on
    // Android; on Windows/Linux it falls back to the iOS action sheet, so the
    // package is used on iOS and Android only.
    if (style.handledByPackage &&
        (PlatformInfo.isIOS || PlatformInfo.isAndroid)) {
      return AdaptivePopupMenuButton.widget<T>(
        items: [
          for (final item in items)
            AdaptivePopupMenuItem<T>(
              label: item.label,
              value: item.value,
              selected: item.selected,
            ),
        ],
        onSelected: (index, _) => onSelected(items[index].value),
        child: child,
      );
    }

    if (style.isCupertino) {
      return CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: () => _showActionSheet(context),
        child: child,
      );
    }

    return PopupMenuButton<T>(
      itemBuilder: (_) => [
        for (final item in items)
          CheckedPopupMenuItem<T>(
            value: item.value,
            checked: item.selected,
            child: Text(item.label),
          ),
      ],
      onSelected: onSelected,
      child: child,
    );
  }

  Future<void> _showActionSheet(BuildContext context) async {
    final selected = await showCupertinoModalPopup<T>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: title != null ? Text(title!) : null,
        actions: [
          for (final item in items)
            CupertinoActionSheetAction(
              isDefaultAction: item.selected,
              onPressed: () => Navigator.of(sheetContext).pop(item.value),
              child: Text(item.label),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (selected != null) onSelected(selected);
  }
}
