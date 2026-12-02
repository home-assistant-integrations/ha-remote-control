import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/dashboard/dashboard_parser.dart';
import 'package:ha_remote_control/dashboard/remote_model.dart';

import 'bubble_card_test.dart' show describe, fixture;

Map<String, dynamic> send(String command) => {
  'action': 'perform-action',
  'perform_action': 'remote.send_command',
  'target': {'entity_id': 'remote.tv'},
  'data': {'command': command},
};

ServiceAction sent(String command) => ServiceAction(
  domain: 'remote',
  service: 'send_command',
  target: const {'entity_id': 'remote.tv'},
  data: {'command': command},
);

/// Parses a dashboard with one view holding [cards].
RemoteNode? view(List<Map<String, dynamic>> cards) {
  final remotes = parseDashboard(
    {
      'views': [
        {'title': 'TV', 'cards': cards},
      ],
    },
    friendlyNames: const {'switch.tv': 'Television'},
  );
  return remotes.isEmpty ? null : remotes.single.root;
}

void main() {
  test('chip-style action list becomes one row', () {
    final root = view([
      {
        'type': 'custom:mushroom-chips-card',
        'chips': [
          {
            'type': 'action',
            'icon': 'mdi:volume-plus',
            'tap_action': send('up'),
          },
          {
            'type': 'action',
            'icon': 'mdi:volume-minus',
            'tap_action': send('down'),
          },
          {'type': 'weather', 'entity': 'weather.home'},
        ],
      },
    ])!;
    expect(describe(root), 'col[row[, ]]');
    expect(root.buttons.map((b) => b.action), [sent('up'), sent('down')]);
    expect(root.buttons.first.icon, 'mdi:volume-plus');
  });

  test('untyped objects with actions become buttons named by label', () {
    final root = view([
      {
        'type': 'custom:some-remote-card',
        'keys': [
          {'label': 'Up', 'tap_action': send('up')},
          {
            'label': 'Down',
            'tap_action': send('down'),
            'hold_action': send('down'),
          },
        ],
      },
    ])!;
    expect(describe(root), 'col[row[Up, Down]]');
    expect(root.buttons.last.holdRepeats, isTrue);
  });

  test('known cards inside an unknown wrapper keep their layout', () {
    final root = view([
      {
        'type': 'conditional',
        'conditions': [
          {'entity': 'switch.tv', 'state': 'on'},
        ],
        'card': {
          'type': 'horizontal-stack',
          'cards': [
            {'type': 'button', 'name': 'A', 'tap_action': send('a')},
            {'type': 'button', 'name': 'B', 'tap_action': send('b')},
          ],
        },
      },
    ])!;
    expect(describe(root), 'col[row[A, B]]');
  });

  test('unknown card with its own toggle action is a button', () {
    final root = view([
      {
        'type': 'tile',
        'entity': 'switch.tv',
        'tap_action': {'action': 'toggle'},
      },
    ])!;
    final button = root.buttons.single;
    expect(button.name, 'Television');
    expect(button.action, const ToggleAction('switch.tv'));
  });

  test('nested objects inherit the nearest entity for toggle', () {
    final root = view([
      {
        'type': 'custom:panel-card',
        'entity': 'switch.tv',
        'rows': [
          {
            'entity': 'light.lamp',
            'buttons': [
              {
                'name': 'Lamp',
                'tap_action': {'action': 'toggle'},
              },
            ],
          },
          {
            'name': 'TV',
            'tap_action': {'action': 'toggle'},
          },
        ],
      },
    ])!;
    expect(root.buttons.map((b) => b.action), const [
      ToggleAction('light.lamp'),
      ToggleAction('switch.tv'),
    ]);
  });

  test('title becomes a heading and long lists become a grid', () {
    final root = view([
      {
        'type': 'custom:keypad-card',
        'title': 'Numbers',
        'buttons': [
          for (var i = 1; i <= 6; i++) {'name': '$i', 'tap_action': send('$i')},
        ],
      },
    ])!;
    expect(describe(root), 'col[col[h(Numbers), grid[1, 2, 3, 4, 5, 6]]]');
  });

  test('cards and objects without supported actions are ignored', () {
    expect(
      view([
        {
          'type': 'custom:mushroom-chips-card',
          'title': 'Nothing here',
          'chips': [
            {'type': 'entity', 'entity': 'sensor.x'},
            {
              'icon': 'mdi:home',
              'tap_action': {'action': 'navigate'},
            },
            {
              'tap_action': {'action': 'more-info'},
            },
          ],
        },
        {'type': 'tile', 'entity': 'light.c'},
      ]),
      isNull,
    );
  });

  test('unknown Bubble Card types are scanned generically', () {
    final root = view([
      {
        'type': 'custom:bubble-card',
        'card_type': 'button',
        'entity': 'switch.tv',
        'name': 'TV',
        'tap_action': {'action': 'toggle'},
      },
    ])!;
    expect(root.buttons.single.action, const ToggleAction('switch.tv'));
    expect(root.buttons.single.name, 'TV');
  });

  test('the media-control dashboard is unchanged', () {
    // Its select cards have no actions and stay hidden.
    final dmp = parseDashboard(fixture('media_control')).last;
    expect(dmp.root.buttons, hasLength(11));
  });
}
