import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/dashboard/dashboard_parser.dart';
import 'package:ha_remote_control/dashboard/i18n_catalogue.dart';
import 'package:ha_remote_control/dashboard/remote_model.dart';
import 'package:ha_remote_control/dashboard/remotes_repository.dart';
import 'package:ha_remote_control/ha/ha_api.dart';
import 'package:ha_remote_control/core/errors.dart';

Map<String, dynamic> fixture(String name) =>
    jsonDecode(File('test/fixtures/$name.json').readAsStringSync())
        as Map<String, dynamic>;

/// Compact text form of a node tree: `col[…]`, `row[…]`, `center[…]`,
/// `h(text)`, buttons as `name` (+ `@WxH` when sized).
String describe(RemoteNode node) => switch (node) {
  ColumnNode(:final children) => 'col[${children.map(describe).join(', ')}]',
  RowNode(:final children, :final centered) =>
    '${centered ? 'center' : 'row'}[${children.map(describe).join(', ')}]',
  GridNode(:final children) => 'grid[${children.map(describe).join(', ')}]',
  HeadingNode(:final text) => 'h($text)',
  SelectNode(:final name, :final current) => 'select($name=$current)',
  ButtonNode(:final name, :final width, :final height) =>
    width != null || height != null
        ? '$name@${width?.toInt() ?? '-'}x${height?.toInt() ?? '-'}'
        : name,
};

class FakeChannel implements CommandChannel {
  FakeChannel(this.handler);
  final dynamic Function(Map<String, dynamic>) handler;
  final sent = <String>[];

  @override
  Future<dynamic> sendCommand(Map<String, dynamic> command) async {
    sent.add(command['type'] as String);
    return handler(command);
  }
}

ButtonNode upKey(List<Remote> remotes) =>
    remotes.first.root.buttons.firstWhere((b) => b.icon == 'mdi:chevron-up');

void main() {
  final catalogue = extractI18nCatalogue(
    File('test/fixtures/i18n_card.js').readAsStringSync(),
  );
  List<Remote> parse(String locale) => parseDashboard(
    fixture('media_control'),
    translator: I18nTranslator(catalogue, locale),
  );

  test('every view of the media-control dashboard becomes a remote', () {
    expect(parse('en').map((r) => r.name), ['Apple TV', 'Amp', 'DMP-A6']);
  });

  test('Apple TV: heading, centred D-pad rows, shared-width rows', () {
    final appleTv = parse('de-CH').first;
    expect(
      describe(appleTv.root),
      'col[col[h(Apple TV Wohnzimmer), center[Power@64x64, Previous@64x64, Next@64x64, Play/Pause@64x64], col['
      'center[Hoch@64x64], '
      'center[Left@64x64, OK@80x80, Right@64x64], '
      'center[Runter@64x64], '
      'row[Zurück@-x52, TV@-x52], '
      'row[Leiser@-x52, Lauter@-x52]]]]',
    );
  });

  test('sub-button actions, hold actions and visibility', () {
    final buttons = parse('en').first.root.buttons.toList();
    final up = buttons.firstWhere((b) => b.icon == 'mdi:chevron-up');
    expect(up.name, 'Up');
    expect(up.icon, 'mdi:chevron-up');
    expect(up.showName, isFalse);
    expect(up.showIcon, isTrue);
    expect(
      up.action,
      const ServiceAction(
        domain: 'button',
        service: 'press',
        target: {'entity_id': 'button.wohnzimmer_apple_tv_wohnzimmer_up'},
      ),
    );
    expect(up.holdAction, const NoAction());
    expect(up.holdRepeats, isFalse);

    final ok = buttons.firstWhere((b) => b.name == 'OK');
    expect(ok.showName, isTrue);
    expect(ok.showIcon, isFalse);

    final back = buttons.firstWhere((b) => b.name == 'Back');
    expect(
      back.holdAction,
      const ServiceAction(
        domain: 'button',
        service: 'press',
        target: {
          'entity_id': 'button.wohnzimmer_apple_tv_wohnzimmer_back_long_press',
        },
      ),
    );
    expect(back.holdRepeats, isFalse);
  });

  test('Amp: plain separator heading and text-only input keys', () {
    final amp = parse('de').elementAt(1);
    expect(
      describe(amp.root),
      'col[col[h(Pro-Ject PreBox DS2), col['
      'row[Ein@-x52, Aus@-x52], '
      'row[Leiser@-x52, Lauter@-x52], '
      'row[1@-x52, 2@-x52, 3@-x52, 4@-x52, 5@-x52]]]]',
    );
  });

  test('DMP-A6: input/output selectors, missing keys readable', () {
    final dmp = parse('en').last;
    // Without entity states the selectors are there but disabled.
    expect(dmp.root.selects.map((s) => (s.name, s.enabled)), [
      ('Input', false),
      ('Output', false),
    ]);
    expect(dmp.root.buttons.map((b) => b.name), [
      'Previous',
      'Play pause',
      'Next',
      'Volume down',
      'Mute',
      'Volume up',
      'Shuffle',
      'Repeat',
      'Display',
      'Restart',
      'Off',
    ]);
    // `confirmation` is ignored: the action is still the plain service call.
    final restart = dmp.root.buttons.firstWhere((b) => b.name == 'Restart');
    expect(restart.action, isA<ServiceAction>());
  });

  group('Bubble Card select', () {
    const input = 'select.wohnzimmer_dmp_a6_audio_input';
    const states = {
      input: HaState(
        entityId: input,
        state: 'Optical',
        attributes: {
          'friendly_name': 'DMP-A6 Audio input',
          'options': ['USB', 'Optical', 'Coax'],
        },
      ),
    };

    test('options and current option come from the entity state', () {
      final dmp = parseDashboard(
        fixture('media_control'),
        states: states,
        translator: I18nTranslator(catalogue, 'de'),
      ).last;
      final select = dmp.root.selects.first;
      expect(select.entityId, input);
      expect(select.icon, 'mdi:import');
      expect(select.options, ['USB', 'Optical', 'Coax']);
      expect(select.current, 'Optical');
      expect(select.enabled, isTrue);
      expect(
        select.actionFor('Coax'),
        const ServiceAction(
          domain: 'select',
          service: 'select_option',
          data: {'option': 'Coax'},
          target: {'entity_id': input},
        ),
      );
      // Unknown state: shown disabled.
      expect(dmp.root.selects.last.enabled, isFalse);
    });

    Remote single(Map<String, dynamic> card, Map<String, HaState> states) =>
        parseDashboard({
          'views': [
            {
              'title': 'R',
              'cards': [card],
            },
          ],
        }, states: states).single;

    test('input_select, name from friendly name, unknown current state', () {
      final remote = single(
        {
          'type': 'custom:bubble-card',
          'card_type': 'select',
          'entity': 'input_select.mode',
        },
        const {
          'input_select.mode': HaState(
            entityId: 'input_select.mode',
            state: 'unavailable',
            attributes: {
              'friendly_name': 'Mode',
              'options': ['A', 'B'],
            },
          ),
        },
      );
      // A view with only a selector is still a remote.
      final select = remote.root.selects.single;
      expect(select.name, 'Mode');
      expect(select.current, isNull);
      expect(select.actionFor('B').domain, 'input_select');
    });

    test('select card for another domain is scanned generically', () {
      expect(
        parseDashboard({
          'views': [
            {
              'cards': [
                {
                  'type': 'custom:bubble-card',
                  'card_type': 'select',
                  'entity': 'media_player.tv',
                },
              ],
            },
          ],
        }),
        isEmpty,
      );
    });
  });

  test('media-player card adds a power toggle key', () {
    final power = parse('en').first.root.buttons.first;
    expect(power.name, 'Power');
    expect(power.icon, 'mdi:power');
    expect(power.showName, isFalse);
    expect(
      power.action,
      const ServiceAction(
        domain: 'media_player',
        service: 'toggle',
        target: {'entity_id': 'media_player.wohnzimmer_apple_tv_wohnzimmer'},
      ),
    );
  });

  test('media-player row: previous, next and play/pause targets', () {
    final keys = parse('en').first.root.buttons.take(4).toList();
    const target = {'entity_id': 'media_player.wohnzimmer_apple_tv_wohnzimmer'};
    expect(keys.map((b) => b.icon), [
      'mdi:power',
      'mdi:skip-previous',
      'mdi:skip-next',
      'mdi:play-pause',
    ]);
    expect(keys.map((b) => b.action), const [
      ServiceAction(domain: 'media_player', service: 'toggle', target: target),
      ServiceAction(
        domain: 'media_player',
        service: 'media_previous_track',
        target: target,
      ),
      ServiceAction(
        domain: 'media_player',
        service: 'media_next_track',
        target: target,
      ),
      ServiceAction(
        domain: 'media_player',
        service: 'media_play_pause',
        target: target,
      ),
    ]);
  });

  test('media-player card with hidden buttons leaves them out', () {
    final remotes = parseDashboard({
      'views': [
        {
          'title': 'TV',
          'cards': [
            {
              'type': 'custom:bubble-card',
              'card_type': 'media-player',
              'entity': 'media_player.tv',
              'hide': {
                'power_button': true,
                'previous_button': true,
                'next_button': true,
                'play_pause_button': true,
              },
            },
            {
              'type': 'button',
              'name': 'X',
              'tap_action': {'action': 'toggle'},
              'entity': 'switch.x',
            },
          ],
        },
      ],
    });
    expect(remotes.single.root.buttons.map((b) => b.name), ['X']);
  });

  test('plain sub_button list is one row', () {
    final remotes = parseDashboard({
      'views': [
        {
          'title': 'TV',
          'cards': [
            {
              'type': 'custom:bubble-card',
              'card_type': 'sub-buttons',
              'sub_button': [
                {
                  'name': 'Power',
                  'icon': 'mdi:power',
                  'tap_action': {'action': 'toggle'},
                  'entity': 'switch.tv',
                },
                {'name': 'Nothing'},
              ],
            },
          ],
        },
      ],
    });
    expect(describe(remotes.single.root), 'col[col[row[Power, Nothing]]]');
    expect(
      remotes.single.root.buttons.first.action,
      const ToggleAction('switch.tv'),
    );
    expect(remotes.single.root.buttons.last.enabled, isFalse);
  });

  test('without a catalogue, t: names become readable text', () {
    final remotes = parseDashboard(fixture('media_control'));
    expect(upKey(remotes).name, 'Up');
    expect(
      describe(remotes.first.root),
      startsWith('col[col[h(Apple tv living room)'),
    );
  });

  group('RemotesRepository i18n catalogue', () {
    final source = File('test/fixtures/i18n_card.js').readAsStringSync();
    final dataUrl =
        'data:text/javascript;base64,${base64Encode(utf8.encode(source))}';

    FakeChannel channel(Object? Function() resources) => FakeChannel(
      (cmd) => switch (cmd['type']) {
        'lovelace/dashboards/list' => [
          {'url_path': 'media-control', 'title': 'Media Control'},
        ],
        'lovelace/config' => fixture('media_control'),
        'lovelace/resources' => resources(),
        _ => const [],
      },
    );

    test('reads the catalogue from an inline data: module', () async {
      final ch = channel(
        () => [
          {
            'url': '/local/community/Bubble-Card/bubble-card.js',
            'type': 'module',
          },
          {'url': dataUrl, 'type': 'module'},
        ],
      );
      final fetched = <String>[];
      final remotes = await RemotesRepository(
        HaApi(ch),
        localeTag: 'de-CH',
        fetchResource: (url) async {
          fetched.add(url);
          return null;
        },
      ).load('Media Control');
      expect(upKey(remotes).name, 'Hoch');
      // Unrelated modules are not downloaded.
      expect(fetched, isEmpty);
    });

    test('fetches an i18n module that is a server file', () async {
      final ch = channel(
        () => [
          {'url': '/local/i18n-card.js?v=1', 'type': 'module'},
        ],
      );
      final remotes = await RemotesRepository(
        HaApi(ch),
        localeTag: 'de',
        fetchResource: (url) async =>
            url == '/local/i18n-card.js?v=1' ? source : null,
      ).load('media-control');
      expect(upKey(remotes).name, 'Hoch');
    });

    test('resource errors fall back to readable keys', () async {
      final ch = channel(
        () =>
            throw const ServiceCallFailed('Unauthorized', code: 'unauthorized'),
      );
      final remotes = await RemotesRepository(
        HaApi(ch),
        localeTag: 'de',
      ).load('media-control');
      expect(remotes, hasLength(3));
      expect(upKey(remotes).name, 'Up');
    });

    test('dashboards without i18n-card skip lovelace/resources', () async {
      final ch = FakeChannel(
        (cmd) => switch (cmd['type']) {
          'lovelace/dashboards/list' => [
            {'url_path': 'r', 'title': 'R'},
          ],
          'lovelace/config' => fixture('masonry'),
          _ => const [],
        },
      );
      await RemotesRepository(HaApi(ch)).load('r');
      expect(ch.sent, isNot(contains('lovelace/resources')));
    });
  });
}
