import 'package:collection/collection.dart';

import '../ha/ha_api.dart' show HaState;
import 'i18n_catalogue.dart';
import 'remote_model.dart';

/// Converts a Lovelace dashboard configuration into remotes: one per visible
/// view that contains at least one supported button.
///
/// Known cards: `button`, `horizontal-stack`, `vertical-stack`, `grid`
/// (nested), Bubble Card `sub-buttons`, `separator`, `media-player` and
/// `select` (options and current option from [states]), and
/// `i18n-card` wrappers (translated with [translator]), in masonry/panel
/// views (`cards`) and sections views (`sections[].cards`). Any other card is
/// scanned generically for objects with a supported tap/hold action.
List<Remote> parseDashboard(
  Map<String, dynamic> config, {
  Map<String, String> friendlyNames = const {},
  Map<String, HaState> states = const {},
  I18nTranslator? translator,
}) {
  final parser = _Parser(
    friendlyNames,
    states,
    translator ?? I18nTranslator(const {}, 'en'),
  );
  final views = config['views'];
  if (views is! List) return const [];

  final remotes = <Remote>[];
  for (final (index, view) in views.indexed) {
    if (view is! Map) continue;
    if (view['visible'] == false) continue;

    final children = <RemoteNode>[
      ...parser.cards(view['cards']),
      for (final section in _list(view['sections']))
        if (section is Map) ?parser.section(section),
    ];
    final root = ColumnNode(children);
    if (root.buttons.isEmpty && root.selects.isEmpty) continue;

    final title = _nonEmpty(view['title']);
    final path = _nonEmpty(view['path']);
    remotes.add(
      Remote(
        name: title ?? path ?? 'Remote ${index + 1}',
        path: path,
        root: root,
      ),
    );
  }
  return remotes;
}

/// Parses a card's `tap_action` (exposed for tests).
ButtonAction parseTapAction(Object? action, {String? entity}) {
  if (action is! Map) return const NoAction();
  switch (action['action']) {
    case 'perform-action' || 'call-service':
      final name = action['perform_action'] ?? action['service'];
      if (name is! String) return const NoAction();
      final dot = name.indexOf('.');
      if (dot <= 0 || dot == name.length - 1) return const NoAction();
      return ServiceAction(
        domain: name.substring(0, dot),
        service: name.substring(dot + 1),
        data: _map(action['data'] ?? action['service_data']),
        target: _map(action['target']),
      );
    case 'toggle':
      return entity != null ? ToggleAction(entity) : const NoAction();
    default:
      return const NoAction();
  }
}

class _Parser {
  _Parser(this.friendlyNames, this.states, this.translator);

  final Map<String, String> friendlyNames;
  final Map<String, HaState> states;
  final I18nTranslator translator;

  List<RemoteNode> cards(Object? cards) => [
    for (final c in _list(cards))
      if (c is Map) ?card(c),
  ];

  RemoteNode? card(Map<dynamic, dynamic> c) {
    switch (c['type']) {
      case 'button':
        return button(c);
      case 'horizontal-stack':
        final children = cards(c['cards']);
        return children.isEmpty ? null : RowNode(children);
      case 'vertical-stack':
        final children = cards(c['cards']);
        return children.isEmpty ? null : ColumnNode(children);
      case 'grid':
        final children = cards(c['cards']);
        if (children.isEmpty) return null;
        final columns = c['columns'];
        return GridNode(
          columns: columns is int && columns > 0 ? columns : 3,
          square: c['square'] is bool ? c['square'] as bool : true,
          children: children,
        );
      case 'custom:i18n-card':
        final translated = translator.translateCard(
          c['card'],
          overrides: c['translations'],
        );
        return translated is Map ? card(translated) : null;
      case 'custom:bubble-card':
        return bubbleCard(c);
      default:
        return genericCard(c);
    }
  }

  /// Unknown card: the card itself is a button if it has a supported action,
  /// followed by whatever its other values contain. A `title`/`heading` is
  /// shown above the buttons found.
  RemoteNode? genericCard(Map<dynamic, dynamic> c) {
    final entity = _nonEmpty(c['entity']);
    final children = <RemoteNode>[
      if (_hasAction(c, entity)) genericButton(c, entity),
      for (final MapEntry(:key, :value) in c.entries)
        if (!_cardOwnKeys.contains(key)) ?scan(value, entity),
    ];
    if (children.isEmpty) return null;
    final title = _nonEmpty(c['title']) ?? _nonEmpty(c['heading']);
    if (title != null) {
      return ColumnNode([
        HeadingNode(title, icon: _nonEmpty(c['icon'])),
        ...children,
      ]);
    }
    return children.length == 1 ? children.single : ColumnNode(children);
  }

  /// Generic scan of a card's JSON value. [entity] is the nearest enclosing
  /// `entity`, used by `toggle` actions.
  RemoteNode? scan(Object? v, String? entity) {
    if (v is Map) {
      if (v['type'] is String) return card(v);
      final own = _nonEmpty(v['entity']) ?? entity;
      if (_hasAction(v, own)) return genericButton(v, own);
      final children = [for (final value in v.values) ?scan(value, own)];
      return switch (children) {
        [] => null,
        [final only] => only,
        _ => ColumnNode(children),
      };
    }
    if (v is List) {
      final children = [for (final item in v) ?scan(item, entity)];
      if (children.isEmpty) return null;
      if (children.length == 1) return children.single;
      if (children.every((c) => c is ButtonNode)) {
        return children.length > _maxRowButtons
            ? GridNode(columns: 4, square: false, children: children)
            : RowNode(children);
      }
      return ColumnNode(children);
    }
    return null;
  }

  bool _hasAction(Map<dynamic, dynamic> m, String? entity) {
    final (tap, hold, repeats) = actions(m, entity);
    return tap is! NoAction || hold is! NoAction;
  }

  ButtonNode genericButton(Map<dynamic, dynamic> b, String? entity) {
    final (action, hold, repeats) = actions(b, entity);
    return ButtonNode(
      name:
          _nonEmpty(b['name']) ??
          _nonEmpty(b['label']) ??
          (entity != null ? friendlyNames[entity] : null) ??
          entity ??
          '',
      icon: _nonEmpty(b['icon']),
      showName: b['show_name'] is bool ? b['show_name'] as bool : true,
      showIcon: b['show_icon'] is bool ? b['show_icon'] as bool : true,
      action: action,
      holdAction: hold,
      holdRepeats: repeats,
    );
  }

  RemoteNode? bubbleCard(Map<dynamic, dynamic> c) {
    switch (c['card_type']) {
      case 'separator':
        final text = _nonEmpty(c['name']);
        return text == null
            ? null
            : HeadingNode(text, icon: _nonEmpty(c['icon']));
      case 'media-player':
        // Bubble Card's media buttons, in its order. It picks turn_on/off and
        // play/pause from live state and shows previous/next only while
        // media is active; without live state the app always shows them and
        // uses the toggling services. The volume slider is not mapped.
        final entity = _nonEmpty(c['entity']);
        if (entity == null) return null;
        final hide = c['hide'] is Map ? c['hide'] as Map : const {};
        final keys = [
          for (final (key, name, icon, service) in _mediaButtons)
            if (hide['${key}_button'] != true)
              ButtonNode(
                name: name,
                icon: icon,
                showName: false,
                action: ServiceAction(
                  domain: 'media_player',
                  service: service,
                  target: {'entity_id': entity},
                ),
                width: 64,
                height: 64,
              ),
        ];
        return keys.isEmpty ? null : RowNode(keys, centered: true);
      case 'sub-buttons':
        final entity = _nonEmpty(c['entity']);
        final sub = c['sub_button'];
        final rows = <RemoteNode>[
          if (sub is List)
            ?subButtonRow(sub, entity)
          else if (sub is Map) ...[
            for (final key in const ['main', 'bottom'])
              for (final entry in _list(sub[key]))
                if (entry is Map)
                  ?(entry['group'] is List
                      ? subButtonRow(entry['group'] as List, entity)
                      : subButtonRow([entry], entity)),
          ],
        ];
        return rows.isEmpty ? null : ColumnNode(rows);
      case 'select':
        return select(c) ?? genericCard(c);
      default:
        return genericCard(c);
    }
  }

  /// Bubble Card `select` on a `select`/`input_select` entity; `null` for
  /// other entities (media player sources, …).
  SelectNode? select(Map<dynamic, dynamic> c) {
    final entity = _nonEmpty(c['entity']);
    if (entity == null) return null;
    final domain = entity.split('.').first;
    if (domain != 'select' && domain != 'input_select') return null;
    final state = states[entity];
    final options = state?.options ?? const <String>[];
    return SelectNode(
      name:
          _nonEmpty(c['name']) ??
          state?.friendlyName ??
          friendlyNames[entity] ??
          entity,
      icon: _nonEmpty(c['icon']),
      entityId: entity,
      options: options,
      current: options.contains(state?.state) ? state!.state : null,
    );
  }

  /// One row of Bubble Card sub-buttons. Buttons that all have a fixed
  /// width (`fill_width: false`) keep it and are centred.
  RowNode? subButtonRow(List<dynamic> entries, String? cardEntity) {
    final buttons = [
      for (final e in entries)
        if (e is Map) subButton(e, cardEntity),
    ];
    if (buttons.isEmpty) return null;
    return RowNode(buttons, centered: buttons.every((b) => b.width != null));
  }

  ButtonNode subButton(Map<dynamic, dynamic> b, String? cardEntity) {
    final entity = _nonEmpty(b['entity']) ?? cardEntity;
    final icon = _nonEmpty(b['icon']);
    final fixedWidth = b['fill_width'] == false;
    final (action, hold, repeats) = actions(b, entity);
    return ButtonNode(
      name:
          _nonEmpty(b['name']) ??
          (entity != null ? friendlyNames[entity] : null) ??
          '',
      icon: icon,
      // Bubble Card hides sub-button names unless asked; without an icon
      // the name is all there is.
      showName: b['show_name'] is bool ? b['show_name'] as bool : icon == null,
      showIcon: b['show_icon'] is bool ? b['show_icon'] as bool : true,
      action: action,
      holdAction: hold,
      holdRepeats: repeats,
      width: fixedWidth ? _double(b['width']) ?? 64 : null,
      height: _double(b['custom_height']),
    );
  }

  /// Tap action, separate hold action, and whether holding repeats the tap.
  (ButtonAction, ButtonAction, bool) actions(
    Map<dynamic, dynamic> c,
    String? entity,
  ) {
    final tap = c['tap_action'];
    final action = parseTapAction(tap, entity: entity);
    final holdConfig = c['hold_action'];
    if (action is! NoAction &&
        holdConfig != null &&
        const DeepCollectionEquality().equals(holdConfig, tap)) {
      return (action, const NoAction(), true);
    }
    return (action, parseTapAction(holdConfig, entity: entity), false);
  }

  /// A sections-view section: buttons only → 4-column grid, else a column.
  RemoteNode? section(Map<dynamic, dynamic> s) {
    final children = cards(s['cards']);
    if (children.isEmpty) return null;
    return children.every((c) => c is ButtonNode)
        ? GridNode(columns: 4, square: false, children: children)
        : ColumnNode(children);
  }

  ButtonNode button(Map<dynamic, dynamic> c) {
    final entity = _nonEmpty(c['entity']);
    final (action, hold, repeats) = actions(c, entity);
    return ButtonNode(
      name:
          _nonEmpty(c['name']) ??
          (entity != null ? friendlyNames[entity] : null) ??
          entity ??
          '',
      icon: _nonEmpty(c['icon']),
      showName: c['show_name'] is bool ? c['show_name'] as bool : true,
      showIcon: c['show_icon'] is bool ? c['show_icon'] as bool : true,
      action: action,
      holdAction: hold,
      holdRepeats: repeats,
    );
  }
}

List<dynamic> _list(Object? v) => v is List ? v : const [];

Map<String, dynamic> _map(Object? v) =>
    v is Map ? v.map((k, val) => MapEntry('$k', val)) : const {};

/// Bubble Card media-player buttons: `hide` key prefix, name, icon, service.
const _mediaButtons = [
  ('power', 'Power', 'mdi:power', 'toggle'),
  ('previous', 'Previous', 'mdi:skip-previous', 'media_previous_track'),
  ('next', 'Next', 'mdi:skip-next', 'media_next_track'),
  ('play_pause', 'Play/Pause', 'mdi:play-pause', 'media_play_pause'),
];

/// Keys of an unknown card that are not scanned for buttons: its own
/// actions (already used) and its title.
const _cardOwnKeys = {
  'type',
  'tap_action',
  'hold_action',
  'double_tap_action',
  'title',
  'heading',
};

/// Longer lists of generic buttons become a 4-column grid.
const _maxRowButtons = 5;

double? _double(Object? v) => v is num && v > 0 ? v.toDouble() : null;

String? _nonEmpty(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
