import 'dart:convert';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart'
    show MissingPluginException, PlatformException;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../ha/tokens.dart';
import 'app_config.dart';
import 'errors.dart';

/// Persistence of tokens (used by the auth session).
abstract interface class TokenStore {
  Future<HaTokens?> readTokens();
  Future<void> writeTokens(HaTokens tokens);
}

/// Secure persistence of the whole configuration and the HA tokens.
///
/// Implementations must never fall back to insecure storage; failures are
/// reported as [SecureStorageUnavailable].
abstract interface class SecureConfigStore implements TokenStore {
  /// Stored values; missing values are empty.
  Future<AppConfig> readConfig();
  Future<void> writeConfig(AppConfig config);

  /// Deletes configuration, credentials and tokens.
  Future<void> clearAll();
}

class FlutterSecureConfigStore implements SecureConfigStore {
  FlutterSecureConfigStore([FlutterSecureStorage? storage])
    : _storage = storage ?? _defaultStorage();

  final FlutterSecureStorage _storage;

  static const _kServer = 'server_url';
  static const _kUser = 'username';
  static const _kPassword = 'password';
  static const _kDashboard = 'dashboard';
  static const _kTokens = 'tokens';

  /// Every key this store writes. Bulk operations (`readAll`, `deleteAll`)
  /// are avoided: on macOS the legacy file-based keychain rejects
  /// `kSecMatchLimitAll` queries that return data with errSecParam (-50).
  static const _allKeys = [_kServer, _kUser, _kPassword, _kDashboard, _kTokens];

  static FlutterSecureStorage _defaultStorage() => Platform.isMacOS
      // The data-protection keychain needs the keychain-access-groups
      // entitlement and a provisioning profile; the legacy keychain does not.
      ? const FlutterSecureStorage(
          mOptions: MacOsOptions(usesDataProtectionKeychain: false),
        )
      : const FlutterSecureStorage();

  Future<T> _guard<T>(Future<T> Function() op) async {
    try {
      return await op();
    } on PlatformException catch (e) {
      debugPrint('Secure storage failed: ${e.code} ${e.message} ${e.details}');
      throw const SecureStorageUnavailable();
    } on MissingPluginException catch (e) {
      debugPrint('Secure storage plugin missing: $e');
      throw const SecureStorageUnavailable();
    }
  }

  @override
  Future<AppConfig> readConfig() => _guard(() async {
    // Per-key reads, not readAll(): see [_allKeys].
    Future<String> value(String key) async =>
        await _storage.read(key: key) ?? '';
    return AppConfig(
      serverUrl: await value(_kServer),
      username: await value(_kUser),
      password: await value(_kPassword),
      dashboardName: await value(_kDashboard),
    );
  });

  @override
  Future<void> writeConfig(AppConfig config) => _guard(() async {
    await _storage.write(key: _kServer, value: config.serverUrl);
    await _storage.write(key: _kUser, value: config.username);
    await _storage.write(key: _kPassword, value: config.password);
    await _storage.write(key: _kDashboard, value: config.dashboardName);
  });

  @override
  Future<HaTokens?> readTokens() => _guard(() async {
    final raw = await _storage.read(key: _kTokens);
    if (raw == null) return null;
    try {
      return HaTokens.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on Object {
      return null;
    }
  });

  @override
  Future<void> writeTokens(HaTokens tokens) => _guard(
    () => _storage.write(key: _kTokens, value: jsonEncode(tokens.toJson())),
  );

  @override
  Future<void> clearAll() => _guard(() async {
    for (final key in _allKeys) {
      await _storage.delete(key: key);
    }
  });
}

/// In-memory store for tests and for verifying a configuration before it is
/// saved.
class InMemorySecureConfigStore implements SecureConfigStore {
  InMemorySecureConfigStore({AppConfig config = AppConfig.empty, this.tokens})
    : _config = config; // ignore: prefer_initializing_formals

  AppConfig _config;
  HaTokens? tokens;

  @override
  Future<AppConfig> readConfig() async => _config;

  @override
  Future<void> writeConfig(AppConfig config) async => _config = config;

  @override
  Future<HaTokens?> readTokens() async => tokens;

  @override
  Future<void> writeTokens(HaTokens tokens) async => this.tokens = tokens;

  @override
  Future<void> clearAll() async {
    _config = AppConfig.empty;
    tokens = null;
  }
}
