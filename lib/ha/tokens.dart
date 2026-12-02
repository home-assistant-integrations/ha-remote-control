/// Home Assistant OAuth tokens.
class HaTokens {
  const HaTokens({
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
  });

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;

  bool expiresWithin(Duration margin, DateTime now) =>
      !now.add(margin).isBefore(expiresAt);

  HaTokens copyWith({String? accessToken, DateTime? expiresAt}) => HaTokens(
    accessToken: accessToken ?? this.accessToken,
    refreshToken: refreshToken,
    expiresAt: expiresAt ?? this.expiresAt,
  );

  Map<String, dynamic> toJson() => {
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'expires_at': expiresAt.toUtc().toIso8601String(),
  };

  factory HaTokens.fromJson(Map<String, dynamic> json) => HaTokens(
    accessToken: json['access_token'] as String,
    refreshToken: json['refresh_token'] as String,
    expiresAt: DateTime.parse(json['expires_at'] as String),
  );

  @override
  String toString() => 'HaTokens(expiresAt: $expiresAt)';
}
