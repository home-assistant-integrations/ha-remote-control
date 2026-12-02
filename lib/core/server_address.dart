/// Default Home Assistant port for addresses entered without a scheme.
const int defaultHaPort = 8123;

final _hostPattern = RegExp(r'^[A-Za-z0-9]([A-Za-z0-9-]*[A-Za-z0-9])?$');

/// Normalizes a user-entered Home Assistant address.
///
/// - `homeassistant.local` → `http://homeassistant.local:8123`
/// - `192.168.1.10:9000` → `http://192.168.1.10:9000`
/// - `https://ha.example.com` → `https://ha.example.com` (kept as is)
///
/// Paths, queries and fragments are dropped. Throws [FormatException] for
/// input that is not a host or an `http(s)` URL.
Uri normalizeServerAddress(String input) {
  final text = input.trim();
  if (text.isEmpty) throw const FormatException('Address is empty');
  if (text.contains(RegExp(r'\s'))) {
    throw const FormatException('Address contains spaces');
  }

  final hasScheme = text.contains('://');
  final Uri parsed;
  try {
    parsed = Uri.parse(hasScheme ? text : 'http://$text');
  } on FormatException {
    throw const FormatException('Address is not a valid host or URL');
  }

  if (parsed.scheme != 'http' && parsed.scheme != 'https') {
    throw const FormatException('Only http:// and https:// are supported');
  }
  if (parsed.userInfo.isNotEmpty) {
    throw const FormatException('Address must not contain user info');
  }

  final host = parsed.host;
  if (!_isValidHost(host)) {
    throw const FormatException('Address is not a valid host or URL');
  }

  final port = parsed.hasPort
      ? parsed.port
      : (hasScheme ? null : defaultHaPort);

  return Uri(scheme: parsed.scheme, host: host, port: port);
}

/// Whether [uri] sends credentials unencrypted.
bool isInsecure(Uri uri) => uri.scheme == 'http';

bool _isValidHost(String host) {
  if (host.isEmpty) return false;
  // IPv6 literal (Uri strips the brackets).
  if (host.contains(':')) return true;
  final labels = host.split('.');
  return labels.every((l) => l.length <= 63 && _hostPattern.hasMatch(l));
}
