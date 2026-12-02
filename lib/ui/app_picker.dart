import 'app_text_field.dart' show CupertinoLabeled;
import 'flutter_ui.dart';
import 'platform_style.dart';

class AppPickerItem<T> {
  const AppPickerItem({required this.label, required this.value});

  final String label;
  final T value;
}

/// Labelled single-choice drop-down.
///
/// `adaptive_platform_ui` has no counterpart, so this renders a Material 3
/// [DropdownMenu], or on iOS/macOS a Cupertino row that opens an action
/// sheet. [value] is controlled by the caller; changing it updates the shown
/// selection.
class AppPicker<T> extends StatelessWidget {
  const AppPicker({
    super.key,
    required this.label,
    required this.items,
    required this.value,
    required this.onChanged,
    this.placeholder,
    this.enabled = true,
  });

  final String label;
  final List<AppPickerItem<T>> items;
  final T? value;
  final ValueChanged<T> onChanged;

  /// Shown while nothing is selected.
  final String? placeholder;
  final bool enabled;

  AppPickerItem<T>? get _selected =>
      items.where((i) => i.value == value).firstOrNull;

  @override
  Widget build(BuildContext context) {
    if (PlatformStyle.of(context).isCupertino) return _cupertino(context);

    return _MaterialPicker<T>(picker: this);
  }

  Widget _cupertino(BuildContext context) {
    final selected = _selected;
    final textStyle = CupertinoTheme.of(context).textTheme.textStyle;
    return CupertinoLabeled(
      label: label,
      child: Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? () => _showSheet(context) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(color: CupertinoColors.separator),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    selected?.label ?? placeholder ?? '',
                    overflow: TextOverflow.ellipsis,
                    style: selected == null || !enabled
                        ? textStyle.copyWith(
                            color: CupertinoColors.placeholderText.resolveFrom(
                              context,
                            ),
                          )
                        : textStyle,
                  ),
                ),
                Icon(
                  CupertinoIcons.chevron_up_chevron_down,
                  size: 16,
                  color: CupertinoColors.secondaryLabel.resolveFrom(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showSheet(BuildContext context) async {
    final picked = await showCupertinoModalPopup<AppPickerItem<T>>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(label),
        actions: [
          for (final item in items)
            CupertinoActionSheetAction(
              isDefaultAction: item.value == value,
              onPressed: () => Navigator.of(sheetContext).pop(item),
              child: Text(item.label),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.of(sheetContext).pop(),
          child: const Text('Cancel'),
        ),
      ),
    );
    if (picked != null) onChanged(picked.value);
  }
}

/// Material branch. [DropdownMenu] keeps the text of the user's pick even
/// when the caller rejects it (e.g. reverts within the same frame, so
/// `initialSelection` never looks changed); the text is therefore synced
/// to [AppPicker.value] after every build.
class _MaterialPicker<T> extends StatefulWidget {
  const _MaterialPicker({super.key, required this.picker});

  final AppPicker<T> picker;

  @override
  State<_MaterialPicker<T>> createState() => _MaterialPickerState<T>();
}

class _MaterialPickerState<T> extends State<_MaterialPicker<T>> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _sync() {
    if (!mounted) return;
    final label = widget.picker._selected?.label ?? '';
    if (_text.text != label) _text.text = label;
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.picker;
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
    return DropdownMenu<T>(
      controller: _text,
      label: Text(p.label),
      hintText: p.placeholder,
      initialSelection: p._selected?.value,
      enabled: p.enabled,
      requestFocusOnTap: false,
      expandedInsets: EdgeInsets.zero,
      dropdownMenuEntries: [
        for (final item in p.items)
          DropdownMenuEntry<T>(value: item.value, label: item.label),
      ],
      onSelected: (v) {
        if (v == null) return;
        p.onChanged(v);
        // The caller may keep the old value without rebuilding this picker.
        WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
      },
    );
  }
}
