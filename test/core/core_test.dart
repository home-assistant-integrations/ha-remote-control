import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ha_remote_control/core/app_config.dart';
import 'package:ha_remote_control/core/errors.dart';
import 'package:ha_remote_control/core/secure_config_store.dart';
import 'package:ha_remote_control/core/server_address.dart';
import 'package:ha_remote_control/ha/tokens.dart';

void main() {
  group('normalizeServerAddress', () {
    test('bare host gets http and port 8123', () {
      expect(
        normalizeServerAddress('homeassistant.local').toString(),
        'http://homeassistant.local:8123',
      );
    });

    test('bare host with port keeps port', () {
      expect(
        normalizeServerAddress(' 192.168.1.10:9000 ').toString(),
        'http://192.168.1.10:9000',
      );
    });

    test('full https URL is kept with default port', () {
      expect(
        normalizeServerAddress('https://ha.example.com').toString(),
        'https://ha.example.com',
      );
    });

    test('full URL drops path and trailing slash', () {
      expect(
        normalizeServerAddress('http://ha.lan:8123/lovelace/0').toString(),
        'http://ha.lan:8123',
      );
    });

    for (final bad in [
      '',
      '   ',
      'ha local',
      'ftp://ha.local',
      'http://',
      'ha_server!',
      'http://user:pw@ha.local',
    ]) {
      test('rejects "$bad"', () {
        expect(() => normalizeServerAddress(bad), throwsFormatException);
      });
    }

    test('isInsecure', () {
      expect(isInsecure(Uri.parse('http://a')), isTrue);
      expect(isInsecure(Uri.parse('https://a')), isFalse);
    });
  });

  group('AppConfig', () {
    test('isComplete requires all four values', () {
      const full = AppConfig(
        serverUrl: 'http://a:8123',
        username: 'u',
        password: 'p',
        dashboardName: 'd',
      );
      expect(full.isComplete, isTrue);
      expect(full.copyWith(password: '').isComplete, isFalse);
      expect(AppConfig.empty.isComplete, isFalse);
    });

    test('toString hides password', () {
      const c = AppConfig(password: 'secret');
      expect(c.toString(), isNot(contains('secret')));
    });
  });

  group('InMemorySecureConfigStore', () {
    test('write, read, clear', () async {
      final store = InMemorySecureConfigStore();
      const config = AppConfig(
        serverUrl: 'http://a:8123',
        username: 'u',
        password: 'p',
        dashboardName: 'd',
      );
      final tokens = HaTokens(
        accessToken: 'a',
        refreshToken: 'r',
        expiresAt: DateTime.utc(2030),
      );
      await store.writeConfig(config);
      await store.writeTokens(tokens);
      expect(await store.readConfig(), config);
      expect((await store.readTokens())!.accessToken, 'a');
      await store.clearAll();
      expect(await store.readConfig(), AppConfig.empty);
      expect(await store.readTokens(), isNull);
    });
  });

  group('FlutterSecureConfigStore', () {
    test(
      'works without bulk keychain queries (legacy macOS keychain)',
      () async {
        final store = FlutterSecureConfigStore(_LegacyKeychainStorage());
        const config = AppConfig(
          serverUrl: 'http://a:8123',
          username: 'u',
          password: 'p',
          dashboardName: 'd',
        );
        expect(await store.readConfig(), AppConfig.empty);
        await store.writeConfig(config);
        await store.writeTokens(
          HaTokens(
            accessToken: 'a',
            refreshToken: 'r',
            expiresAt: DateTime.utc(2030),
          ),
        );
        expect(await store.readConfig(), config);
        expect((await store.readTokens())!.accessToken, 'a');
        await store.clearAll();
        expect(await store.readConfig(), AppConfig.empty);
        expect(await store.readTokens(), isNull);
      },
    );

    test('platform failures become SecureStorageUnavailable', () async {
      final store = FlutterSecureConfigStore(
        _LegacyKeychainStorage(failEverything: true),
      );
      expect(store.readConfig(), throwsA(isA<SecureStorageUnavailable>()));
    });
  });

  test('HaTokens json roundtrip and expiry', () {
    final t = HaTokens(
      accessToken: 'a',
      refreshToken: 'r',
      expiresAt: DateTime.utc(2030, 1, 1, 12),
    );
    final back = HaTokens.fromJson(t.toJson());
    expect(back.expiresAt, t.expiresAt);
    expect(
      t.expiresWithin(
        const Duration(seconds: 60),
        DateTime.utc(2030, 1, 1, 11, 59, 30),
      ),
      isTrue,
    );
    expect(
      t.expiresWithin(
        const Duration(seconds: 60),
        DateTime.utc(2030, 1, 1, 11),
      ),
      isFalse,
    );
  });
}

/// Mimics the legacy (file-based) macOS keychain: single-item operations
/// work, but `kSecMatchLimitAll` queries with returned data fail with
/// errSecParam (-50).
class _LegacyKeychainStorage extends Fake implements FlutterSecureStorage {
  _LegacyKeychainStorage({this.failEverything = false});

  final bool failEverything;
  final _items = <String, String>{};

  static PlatformException _errSecParam() => PlatformException(
    code: 'Unexpected security result code',
    message: 'One or more parameters passed to a function were not valid.',
    details: -50,
  );

  void _check() {
    if (failEverything) throw _errSecParam();
  }

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _check();
    return _items[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _check();
    if (value == null) {
      _items.remove(key);
    } else {
      _items[key] = value;
    }
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    _check();
    _items.remove(key);
  }

  @override
  Future<Map<String, String>> readAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw _errSecParam();

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw _errSecParam();
}
