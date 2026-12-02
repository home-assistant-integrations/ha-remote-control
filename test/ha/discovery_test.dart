import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/ha/discovery.dart';

void main() {
  group('discoveredServerFrom', () {
    test('prefers internal_url and location_name', () {
      final server = discoveredServerFrom(
        serviceName: 'Home-abc',
        attributes: const {
          'location_name': 'Home',
          'uuid': 'abc',
          'internal_url': 'http://192.168.1.5:8123/',
          'base_url': 'http://10.0.0.1:8123',
        },
        hostAddresses: const ['192.168.1.99'],
        port: 8123,
      );
      expect(server, isNotNull);
      expect(server!.id, 'abc');
      expect(server.name, 'Home');
      expect(server.url, 'http://192.168.1.5:8123');
    });

    test('falls back to base_url when internal_url is empty', () {
      final server = discoveredServerFrom(
        serviceName: 'Home',
        attributes: const {'internal_url': '', 'base_url': 'https://ha.lan'},
        hostAddresses: const [],
        port: 8123,
      );
      expect(server!.url, 'https://ha.lan');
    });

    test('falls back to resolved IPv4 address and port', () {
      final server = discoveredServerFrom(
        serviceName: 'Home',
        attributes: const {'base_url': 'not a url'},
        hostAddresses: const ['fe80::1', '192.168.1.7'],
        hostname: 'homeassistant.local',
        port: 8123,
      );
      expect(server!.url, 'http://192.168.1.7:8123');
      expect(server.name, 'Home');
    });

    test('uses hostname, then bracketed IPv6, when no IPv4 is known', () {
      expect(
        discoveredServerFrom(
          serviceName: 'Home',
          attributes: const {},
          hostAddresses: const ['fd00::5'],
          hostname: 'homeassistant.local.',
          port: 8123,
        )!.url,
        'http://homeassistant.local:8123',
      );
      expect(
        discoveredServerFrom(
          serviceName: 'Home',
          attributes: const {},
          hostAddresses: const ['fd00::5'],
          port: 8123,
        )!.url,
        'http://[fd00::5]:8123',
      );
    });

    test('id falls back to the URL without uuid', () {
      final server = discoveredServerFrom(
        serviceName: 'Home',
        attributes: const {'internal_url': 'http://192.168.1.5:8123'},
        hostAddresses: const [],
        port: 8123,
      );
      expect(server!.id, 'http://192.168.1.5:8123');
    });

    test('returns null when no address is known', () {
      expect(
        discoveredServerFrom(
          serviceName: 'Home',
          attributes: const {},
          hostAddresses: const [],
          port: 8123,
        ),
        isNull,
      );
    });
  });

  group('addDiscovered', () {
    const a = DiscoveredServer(id: 'a', name: 'A', url: 'http://a:8123');
    const b = DiscoveredServer(id: 'b', name: 'B', url: 'http://b:8123');

    test('appends new servers in discovery order', () {
      expect(addDiscovered(addDiscovered(const [], a), b), [a, b]);
    });

    test('replaces a server with the same id in place', () {
      const a2 = DiscoveredServer(id: 'a', name: 'A2', url: 'http://a2:8123');
      expect(addDiscovered(const [a, b], a2), [a2, b]);
    });
  });
}
