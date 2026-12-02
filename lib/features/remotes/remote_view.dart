import '../../dashboard/remote_model.dart';
import '../../ui/flutter_ui.dart';
import 'mdi_icon.dart';
import 'remote_button.dart';
import 'remote_select.dart';

const double _gap = 12;
const double _gridGap = 8;

/// Maximum width of a remote, so it stays remote-sized in wide windows.
const double remoteMaxWidth = 520;

/// Renders a [RemoteNode] tree.
class RemoteNodeView extends StatelessWidget {
  const RemoteNodeView({
    super.key,
    required this.node,
    required this.onPress,
    this.onSelect,
  });

  final RemoteNode node;

  /// Called with the pressed button and the action to send (its tap action,
  /// or its hold action after a long press).
  final void Function(ButtonNode button, ButtonAction action) onPress;

  /// Called when an option is chosen in a selector; without it selectors
  /// are disabled.
  final SelectHandler? onSelect;

  @override
  Widget build(BuildContext context) {
    final node = this.node;
    return switch (node) {
      ButtonNode() => RemoteButton(
        node: node,
        onTrigger: () => onPress(node, node.action),
        onHold: () => onPress(node, node.holdAction),
      ),
      HeadingNode(:final text, :final icon) => _heading(context, text, icon),
      SelectNode() => RemoteSelect(node: node, onSelect: onSelect),
      RowNode(:final children, centered: true) => _centeredRow(children),
      ColumnNode(:final children) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: _spaced([
          for (final c in children) _child(c),
        ], const SizedBox(height: _gap)),
      ),
      RowNode(:final children) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: _spaced([
          for (final c in children) Expanded(child: _child(c)),
        ], const SizedBox(width: _gap)),
      ),
      GridNode() => _grid(node),
    };
  }

  Widget _heading(BuildContext context, String text, String? icon) {
    final style = DefaultTextStyle.of(context).style
        .copyWith(fontSize: 17, fontWeight: FontWeight.w600);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(resolveMdiIcon(icon), size: 22),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Text(text, style: style, overflow: TextOverflow.ellipsis),
          ),
        ],
      ),
    );
  }

  /// Fixed-size buttons, centred; scales down instead of overflowing on
  /// narrow screens.
  Widget _centeredRow(List<RemoteNode> children) {
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: _spaced([
            for (final c in children) _child(c),
          ], const SizedBox(width: _gap)),
        ),
      ),
    );
  }

  Widget _child(RemoteNode child) =>
      RemoteNodeView(node: child, onPress: onPress, onSelect: onSelect);

  /// Rows of exactly [GridNode.columns] equal cells, so every column always
  /// fits the available width.
  Widget _grid(GridNode grid) {
    final rows = <Widget>[];
    for (var i = 0; i < grid.children.length; i += grid.columns) {
      final cells = <Widget>[];
      for (var c = 0; c < grid.columns; c++) {
        final index = i + c;
        Widget cell = index < grid.children.length
            ? _child(grid.children[index])
            : const SizedBox.shrink();
        if (grid.square) cell = AspectRatio(aspectRatio: 1, child: cell);
        cells.add(Expanded(child: cell));
      }
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _spaced(cells, const SizedBox(width: _gridGap)),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: _spaced(rows, const SizedBox(height: _gridGap)),
    );
  }

  static List<Widget> _spaced(List<Widget> items, Widget gap) => [
    for (final (i, w) in items.indexed) ...[if (i > 0) gap, w],
  ];
}
