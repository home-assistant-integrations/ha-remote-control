import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/core/errors.dart';
import 'package:ha_remote_control/dashboard/dashboard_parser.dart';
import 'package:ha_remote_control/dashboard/remote_model.dart';
import 'package:ha_remote_control/dashboard/remotes_repository.dart';
import 'package:ha_remote_control/ha/ha_api.dart';

Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/$name.json').readAsStringSync())
        as Map<String, dynamic>;

class FakeChannel implements CommandChannel {
  FakeChannel(this.handler);
  final dynamic Function(Map<String, dynamic>) handler;
  final sent = <Map<String, dynamic>>[];

  @override
  Future<dynamic> sendCommand(Map<String, dynamic> command) async {
    sent.add(command);
    return handler(command);
  }
}

void main() {
  group('parseTapAction', () {
    test('perform-action', () {
      final a = parseTapAction({
        'action': 'perform-action',
        'perform_action': 'remote.send_command',
        'target': {'entity_id': 'remote.tv'},
        'data': {'command': 'volume_up'},
      });
      expect(
        a,
        const ServiceAction(
          domain: 'remote',
          service: 'send_command',
          target: {'entity_id': 'remote.tv'},
          data: {'command': 'volume_up'},
        ),
      );
    });

    test('legacy call-service equals perform-action', () {
      final legacy = parseTapAction({
        'action': 'call-service',
        'service': 'remote.send_command',
        'service_data': {'command': 'volume_up'},
        'target': {'entity_id': 'remote.tv'},
      });
      final modern = parseTapAction({
        'action': 'perform-action',
        'perform_action': 'remote.send_command',
        'data': {'command': 'volume_up'},
        'target': {'entity_id': 'remote.tv'},
      });
      expect(legacy, modern);
    });

    test('toggle uses card entity', () {
      expect(
        parseTapAction({'action': 'toggle'}, entity: 'switch.amp'),
        const ToggleAction('switch.amp'),
      );
      expect(parseTapAction({'action': 'toggle'}), const NoAction());
    });

    for (final action in ['navigate', 'url', 'more-info', 'none']) {
      test('$action is unsupported', () {
        expect(parseTapAction({'action': action}), const NoAction());
      });
    }

    test('missing or malformed', () {
      expect(parseTapAction(null), const NoAction());
      expect(
        parseTapAction({'action': 'perform-action', 'perform_action': 'bad'}),
        const NoAction(),
      );
    });
  });

  group('parseDashboard (masonry fixture)', () {
    final remotes = parseDashboard(
      fixture('masonry'),
      friendlyNames: {'media_player.avr': 'AV Receiver'},
    );

    test('one remote per visible view with buttons, in order', () {
      expect(remotes.map((r) => r.name), ['TV', 'receiver', 'Remote 5']);
    });

    test('nested stacks and grid preserved, unsupported dropped', () {
      final root = remotes[0].root as ColumnNode;
      expect(root.children, hasLength(1)); // history-graph dropped
      final stack = root.children.single as ColumnNode;
      expect(stack.children[0], isA<RowNode>());
      final grid = stack.children[1] as GridNode;
      expect(grid.columns, 3);
      expect(grid.children, hasLength(9));
      expect(grid.square, isTrue);
    });

    test('button model', () {
      final buttons = remotes[0].root.buttons.toList();
      expect(buttons.first.name, 'Power');
      expect(buttons.first.icon, 'mdi:power');
      expect(buttons.first.action, const ToggleAction('switch.tv'));
      expect(buttons[1].showName, isFalse);
      final vol = buttons.last;
      expect(vol.name, 'Vol +');
      expect(vol.holdRepeats, isTrue);
      expect(buttons.first.holdRepeats, isFalse);
    });

    test('name falls back to friendly name; navigate disabled', () {
      final buttons = remotes[1].root.buttons.toList();
      expect(buttons[0].name, 'AV Receiver');
      expect(buttons[0].enabled, isTrue);
      expect(buttons[1].name, 'Info');
      expect(buttons[1].enabled, isFalse);
    });

    test('name falls back to entity id without friendly name', () {
      final r = parseDashboard({
        'views': [
          {
            'cards': [
              {
                'type': 'button',
                'entity': 'light.x',
                'tap_action': {'action': 'toggle'},
              },
            ],
          },
        ],
      });
      expect(r.single.root.buttons.single.name, 'light.x');
    });
  });

  test('sections view', () {
    final remotes = parseDashboard(fixture('sections'));
    final root = remotes.single.root as ColumnNode;
    expect(root.children, hasLength(2)); // tile-only section dropped
    expect(
      root.children[0],
      isA<GridNode>(),
    ); // heading dropped -> buttons only
    final grid = root.children[1] as GridNode;
    expect(grid.columns, 4);
    expect(remotes.single.root.buttons.map((b) => b.name), ['On', 'A', 'B']);
  });

  group('resolveDashboard', () {
    const list = [
      DashboardInfo(urlPath: 'dashboard-remotes', title: 'Remotes'),
      DashboardInfo(urlPath: 'tv', title: 'Living'),
    ];

    test('match by url path (case-insensitive)', () {
      expect(
        (resolveDashboard(
          'Dashboard-Remotes',
          list,
        ) as ListedDashboard).urlPath,
        'dashboard-remotes',
      );
    });

    test('match by title', () {
      expect(
        (resolveDashboard('remotes', list) as ListedDashboard).urlPath,
        'dashboard-remotes',
      );
    });

    test('url path wins over title', () {
      const l = [
        DashboardInfo(urlPath: 'a', title: 'tv'),
        DashboardInfo(urlPath: 'tv', title: 'B'),
      ];
      expect((resolveDashboard('tv', l) as ListedDashboard).urlPath, 'tv');
    });

    test('default / lovelace', () {
      expect(resolveDashboard('lovelace', list), isA<DefaultDashboard>());
      expect(resolveDashboard('Default', null), isA<DefaultDashboard>());
    });

    test('no match', () {
      expect(
        () => resolveDashboard('nope', list),
        throwsA(isA<DashboardNotFound>()),
      );
    });

    test('list unavailable -> unverified', () {
      expect(resolveDashboard('remotes', null), isA<UnverifiedDashboard>());
    });
  });

  group('RemotesRepository', () {
    test('loads resolved dashboard and parses it', () async {
      final ch = FakeChannel(
        (cmd) => switch (cmd['type']) {
          'lovelace/dashboards/list' => [
            {'url_path': 'dashboard-remotes', 'title': 'Remotes'},
          ],
          'lovelace/config' => fixture('masonry'),
          'get_states' => <dynamic>[],
          _ => null,
        },
      );
      final remotes = await RemotesRepository(HaApi(ch)).load('Remotes');
      expect(remotes.map((r) => r.name).first, 'TV');
      expect(
        ch.sent.firstWhere((c) => c['type'] == 'lovelace/config')['url_path'],
        'dashboard-remotes',
      );
    });

    test(
      'unverified name with config_not_found -> DashboardNotFound',
      () async {
        final ch = FakeChannel(
          (cmd) => switch (cmd['type']) {
            'lovelace/dashboards/list' => throw const ServiceCallFailed(
              'unauthorized',
              code: 'unauthorized',
            ),
            'lovelace/config' => throw const ServiceCallFailed(
              'Unknown',
              code: 'config_not_found',
            ),
            _ => null,
          },
        );
        await expectLater(
          RemotesRepository(HaApi(ch)).load('whatever'),
          throwsA(isA<DashboardNotFound>()),
        );
      },
    );

    test(
      'listed dashboard without stored config -> DashboardNotStored',
      () async {
        final ch = FakeChannel(
          (cmd) => switch (cmd['type']) {
            'lovelace/dashboards/list' => [
              {'url_path': 'remotes', 'title': 'Remotes'},
            ],
            'lovelace/config' => throw const ServiceCallFailed(
              'No config',
              code: 'config_not_found',
            ),
            _ => null,
          },
        );
        await expectLater(
          RemotesRepository(HaApi(ch)).load('remotes'),
          throwsA(isA<DashboardNotStored>()),
        );
      },
    );
  });
}
