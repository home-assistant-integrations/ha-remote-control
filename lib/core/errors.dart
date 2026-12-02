/// Typed failures shown to the user or used for control flow.
sealed class AppException implements Exception {
  const AppException(this.message);

  /// User-facing message.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

class ServerUnreachable extends AppException {
  const ServerUnreachable([
    super.message = 'Home Assistant server unreachable',
  ]);
}

class InvalidCredentials extends AppException {
  const InvalidCredentials([super.message = 'Invalid user name or password']);
}

class MfaNotSupported extends AppException {
  const MfaNotSupported([
    super.message = 'Multi-factor authentication is not supported',
  ]);
}

/// The refresh token was rejected by Home Assistant (internal; triggers a
/// fresh login).
class RefreshRejected extends AppException {
  const RefreshRejected([super.message = 'Refresh token rejected']);
}

class DashboardNotFound extends AppException {
  DashboardNotFound(String name) : super('Dashboard "$name" not found');
}

/// The dashboard exists but has no stored configuration (auto-generated).
class DashboardNotStored extends AppException {
  const DashboardNotStored([
    super.message =
        'The dashboard has no stored configuration. Take control of it in '
        'Home Assistant first.',
  ]);
}

class ServiceCallFailed extends AppException {
  const ServiceCallFailed(super.message, {this.code});

  final String? code;
}

class SecureStorageUnavailable extends AppException {
  const SecureStorageUnavailable([
    super.message =
        'Secure storage is not available on this device, so credentials '
        'cannot be stored.',
  ]);
}

/// The local network cannot be browsed for Home Assistant instances (e.g. no
/// Avahi daemon, local-network access denied). Manual entry still works.
class DiscoveryUnavailable extends AppException {
  const DiscoveryUnavailable([
    super.message =
        'Cannot search the network for Home Assistant. Enter the address '
        'manually.',
  ]);
}

/// Unexpected response from Home Assistant.
class HaProtocolError extends AppException {
  const HaProtocolError(super.message);
}
