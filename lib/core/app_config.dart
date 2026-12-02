/// Connection settings entered by the user. Missing values are empty strings.
class AppConfig {
  const AppConfig({
    this.serverUrl = '',
    this.username = '',
    this.password = '',
    this.dashboardName = '',
  });

  /// Normalized server URL, e.g. `http://homeassistant.local:8123`.
  final String serverUrl;
  final String username;
  final String password;

  /// Dashboard as entered: URL path or title (resolved on every load).
  final String dashboardName;

  static const empty = AppConfig();

  bool get isComplete =>
      serverUrl.isNotEmpty &&
      username.isNotEmpty &&
      password.isNotEmpty &&
      dashboardName.isNotEmpty;

  Uri get serverUri => Uri.parse(serverUrl);

  AppConfig copyWith({
    String? serverUrl,
    String? username,
    String? password,
    String? dashboardName,
  }) => AppConfig(
    serverUrl: serverUrl ?? this.serverUrl,
    username: username ?? this.username,
    password: password ?? this.password,
    dashboardName: dashboardName ?? this.dashboardName,
  );

  @override
  bool operator ==(Object other) =>
      other is AppConfig &&
      other.serverUrl == serverUrl &&
      other.username == username &&
      other.password == password &&
      other.dashboardName == dashboardName;

  @override
  int get hashCode => Object.hash(serverUrl, username, password, dashboardName);

  /// Never prints the password.
  @override
  String toString() =>
      'AppConfig(serverUrl: $serverUrl, username: $username, '
      'dashboardName: $dashboardName)';
}
