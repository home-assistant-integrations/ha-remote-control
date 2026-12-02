import 'package:collection/collection.dart';

const _deepEq = DeepCollectionEquality();

/// What a button does when pressed.
sealed class ButtonAction {
  const ButtonAction();
}

/// Call a Home Assistant service (`perform-action` / legacy `call-service`).
final class ServiceAction extends ButtonAction {
  const ServiceAction({
    required this.domain,
    required this.service,
    this.data = const {},
    this.target = const {},
  });

  final String domain;
  final String service;
  final Map<String, dynamic> data;
  final Map<String, dynamic> target;

  @override
  bool operator ==(Object other) =>
      other is ServiceAction &&
      other.domain == domain &&
      other.service == service &&
      _deepEq.equals(other.data, data) &&
      _deepEq.equals(other.target, target);

  @override
  int get hashCode =>
      Object.hash(domain, service, _deepEq.hash(data), _deepEq.hash(target));

  @override
  String toString() => 'ServiceAction($domain.$service, $data, $target)';
}

/// Toggle the card's entity (`homeassistant.toggle`).
final class ToggleAction extends ButtonAction {
  const ToggleAction(this.entityId);

  final String entityId;

  @override
  bool operator ==(Object other) =>
      other is ToggleAction && other.entityId == entityId;

  @override
  int get hashCode => entityId.hashCode;

  @override
  String toString() => 'ToggleAction($entityId)';
}

/// Missing or unsupported action: the button is shown disabled.
final class NoAction extends ButtonAction {
  const NoAction();

  @override
  bool operator ==(Object other) => other is NoAction;

  @override
  int get hashCode => 0;
}

/// Layout tree of one remote.
sealed class RemoteNode {
  const RemoteNode();

  Iterable<ButtonNode> get buttons;

  /// Selectors in this subtree.
  Iterable<SelectNode> get selects => const [];
}

final class RowNode extends RemoteNode {
  const RowNode(this.children, {this.centered = false});

  final List<RemoteNode> children;

  /// Children keep their own (fixed) size and the row is centred, instead of
  /// sharing the width equally.
  final bool centered;

  @override
  Iterable<ButtonNode> get buttons => children.expand((c) => c.buttons);

  @override
  Iterable<SelectNode> get selects => children.expand((c) => c.selects);
}

final class ColumnNode extends RemoteNode {
  const ColumnNode(this.children);

  final List<RemoteNode> children;

  @override
  Iterable<ButtonNode> get buttons => children.expand((c) => c.buttons);

  @override
  Iterable<SelectNode> get selects => children.expand((c) => c.selects);
}

final class GridNode extends RemoteNode {
  const GridNode({
    required this.columns,
    required this.children,
    this.square = true,
  });

  final int columns;
  final bool square;
  final List<RemoteNode> children;

  @override
  Iterable<ButtonNode> get buttons => children.expand((c) => c.buttons);

  @override
  Iterable<SelectNode> get selects => children.expand((c) => c.selects);
}

/// A text label inside a remote (e.g. a Bubble Card separator).
final class HeadingNode extends RemoteNode {
  const HeadingNode(this.text, {this.icon});

  final String text;

  /// MDI icon name such as `mdi:amplifier`.
  final String? icon;

  @override
  Iterable<ButtonNode> get buttons => const [];
}

final class ButtonNode extends RemoteNode {
  const ButtonNode({
    required this.name,
    this.icon,
    this.showName = true,
    this.showIcon = true,
    this.action = const NoAction(),
    this.holdAction = const NoAction(),
    this.holdRepeats = false,
    this.width,
    this.height,
  });

  /// Sent once on long press when it is not [NoAction].
  final ButtonAction holdAction;

  /// Fixed size from the card, in logical pixels; `null` fills the cell.
  final double? width;
  final double? height;

  final String name;

  /// MDI icon name such as `mdi:volume-plus`.
  final String? icon;
  final bool showName;
  final bool showIcon;
  final ButtonAction action;

  /// Repeat [action] while the button is held.
  final bool holdRepeats;

  bool get enabled => action is! NoAction;

  @override
  Iterable<ButtonNode> get buttons => [this];
}

/// A drop-down that sets a `select`/`input_select` entity's option.
final class SelectNode extends RemoteNode {
  const SelectNode({
    required this.name,
    required this.entityId,
    this.icon,
    this.options = const [],
    this.current,
  });

  final String name;

  /// MDI icon name such as `mdi:import`.
  final String? icon;
  final String entityId;

  /// Options from the entity state when the remote was loaded.
  final List<String> options;

  /// Selected option when loaded; `null` if unknown.
  final String? current;

  bool get enabled => options.isNotEmpty;

  /// `select.select_option` / `input_select.select_option` for [option].
  ServiceAction actionFor(String option) => ServiceAction(
    domain: entityId.split('.').first,
    service: 'select_option',
    data: {'option': option},
    target: {'entity_id': entityId},
  );

  @override
  Iterable<ButtonNode> get buttons => const [];

  @override
  Iterable<SelectNode> get selects => [this];
}

/// One remote = one dashboard view.
class Remote {
  const Remote({required this.name, required this.path, required this.root});

  final String name;
  final String? path;
  final RemoteNode root;
}
