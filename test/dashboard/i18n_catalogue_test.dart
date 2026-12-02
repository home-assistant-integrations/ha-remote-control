import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/dashboard/i18n_catalogue.dart';

void main() {
  final source = File('test/fixtures/i18n_card.js').readAsStringSync();

  group('extractI18nCatalogue', () {
    final catalogue = extractI18nCatalogue(source);

    test('reads every language block', () {
      expect(catalogue.keys, ['en', 'de', 'fr', 'pt-BR']);
      expect(catalogue['de']!['volume_up'], 'Lauter');
      expect(catalogue['de']!['back'], 'Zurück');
      expect(catalogue['pt-BR'], {'up': 'Cima'});
    });

    test('handles escapes, single quotes and comments', () {
      expect(catalogue['fr'], {
        'up': 'Haut',
        'back': 'Retour',
        'display': 'Écran',
        'quote': 'Dit "oui"',
        'confirm': 'Redémarrer le DMP-A6 ?',
      });
    });

    test('returns empty for sources without a catalogue', () {
      expect(extractI18nCatalogue('console.log("hi");'), isEmpty);
      expect(extractI18nCatalogue('const CATALOGUE = { en: { up: '), isEmpty);
    });
  });

  group('I18nTranslator', () {
    final catalogue = extractI18nCatalogue(source);

    test('picks full tag, then base language, then en', () {
      expect(I18nTranslator(catalogue, 'de-CH').language, 'de');
      expect(I18nTranslator(catalogue, 'pt-BR').language, 'pt-BR');
      expect(I18nTranslator(catalogue, 'it-IT').language, 'en');
    });

    test('translates t: strings deep inside a card', () {
      final t = I18nTranslator(catalogue, 'de-DE');
      final card = {
        'type': 'custom:bubble-card',
        'name': 't:apple_tv_living_room',
        'sub_button': [
          {'name': 't:volume_up', 'icon': 'mdi:volume-plus'},
          {'name': 'plain'},
        ],
      };
      expect(t.translateCard(card), {
        'type': 'custom:bubble-card',
        'name': 'Apple TV Wohnzimmer',
        'sub_button': [
          {'name': 'Lauter', 'icon': 'mdi:volume-plus'},
          {'name': 'plain'},
        ],
      });
    });

    test('per-card translations override the catalogue', () {
      final t = I18nTranslator(catalogue, 'de');
      expect(
        t.translateCard(
          't:volume_up',
          overrides: {
            'de': {'volume_up': 'Lautstärke +'},
          },
        ),
        'Lautstärke +',
      );
      // Overrides can add a language the catalogue lacks.
      expect(
        I18nTranslator(catalogue, 'it').translateCard(
          't:up',
          overrides: {
            'it': {'up': 'Su'},
          },
        ),
        'Su',
      );
    });

    test('falls back to en, then to a readable key', () {
      final t = I18nTranslator(catalogue, 'fr');
      expect(t.translateCard('t:volume_down'), 'Volume down');
      expect(t.translateCard('t:dpad_middle'), 'Dpad middle');
      expect(
        I18nTranslator(const {}, 'de').translateCard('t:volume_down'),
        'Volume down',
      );
    });
  });
}
