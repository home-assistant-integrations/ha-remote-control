import '../../dashboard/remote_model.dart';
import '../../ui/app_picker.dart';
import '../../ui/flutter_ui.dart';
import 'mdi_icon.dart';

/// Sets [SelectNode.entityId] to the chosen option; completes with `false`
/// when the service call failed.
typedef SelectHandler = Future<bool> Function(SelectNode node, String option);

/// Drop-down for a `select`/`input_select` entity. The chosen option is shown
/// at once and restored to the previous one when [onSelect] fails.
class RemoteSelect extends StatefulWidget {
  const RemoteSelect({super.key, required this.node, this.onSelect});

  final SelectNode node;

  /// `null` shows the selector disabled.
  final SelectHandler? onSelect;

  @override
  State<RemoteSelect> createState() => _RemoteSelectState();
}

class _RemoteSelectState extends State<RemoteSelect> {
  late String? _value = widget.node.current;

  @override
  void didUpdateWidget(RemoteSelect old) {
    super.didUpdateWidget(old);
    // A reload brings fresh state.
    if (!identical(old.node, widget.node)) _value = widget.node.current;
  }

  Future<void> _choose(String option) async {
    if (option == _value) return;
    final previous = _value;
    setState(() => _value = option);
    final ok = await widget.onSelect!(widget.node, option);
    if (!ok && mounted && _value == option) {
      setState(() => _value = previous);
    }
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final enabled = node.enabled && widget.onSelect != null;
    final picker = AppPicker<String>(
      label: node.name,
      items: [for (final o in node.options) AppPickerItem(label: o, value: o)],
      value: _value,
      // No current option (e.g. the device was off when loading): the
      // options still work once it is on.
      placeholder: enabled ? 'Select…' : 'Unavailable',
      enabled: enabled,
      onChanged: _choose,
    );
    final icon = node.icon;
    if (icon == null) return picker;
    return Row(
      children: [
        Icon(resolveMdiIcon(icon), size: 24),
        const SizedBox(width: 12),
        Expanded(child: picker),
      ],
    );
  }
}
