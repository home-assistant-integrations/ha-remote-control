import 'dart:io' show InternetAddress, InternetAddressType;

import '../core/server_address.dart';

/// mDNS service type Home Assistant's zeroconf integration announces.
const haServiceType = '_home-assistant._tcp';

/// A Home Assistant instance found on the local network.
class DiscoveredServer {
  const DiscoveredServer({
    required this.id,
    required this.name,
    required this.url,
  });

  /// Instance `uuid`, or [url] when the announcement has none.
  final String id;

  /// Location name shown to the user.
  final String name;

  /// Normalized server URL (no trailing slash).
  final String url;

  @override
  bool operator ==(Object other) =>
      other is DiscoveredServer &&
      other.id == id &&
      other.name == name &&
      other.url == url;

  @override
  int get hashCode => Object.hash(id, name, url);

  @override
  String toString() => 'DiscoveredServer($name, $url)';
}

/// Browses the local network for Home Assistant instances.
abstract interface class HaDiscovery {
  /// Emits the instances found so far, in discovery order, each time the
  /// list changes. Browsing stops when the subscription is cancelled.
  /// Emits `DiscoveryUnavailable` as an error when browsing cannot start.
  Stream<List<DiscoveredServer>> browse();
}

/// Builds a [DiscoveredServer] from a resolved `_home-assistant._tcp`
/// service. The URL comes from TXT `internal_url`, else `base_url`, else
/// the resolved address and [port]. Returns `null` when no URL is known.
DiscoveredServer? discoveredServerFrom({
  required String serviceName,
  required Map<String, String> attributes,
  required List<String> hostAddresses,
  String? hostname,
  required int port,
}) {
  final url =
      _normalized(attributes['internal_url']) ??
      _normalized(attributes['base_url']) ??
      _fromAddress(hostAddresses, hostname, port);
  if (url == null) return null;

  final uuid = attributes['uuid']?.trim() ?? '';
  final location = attributes['location_name']?.trim() ?? '';
  return DiscoveredServer(
    id: uuid.isNotEmpty ? uuid : url,
    name: location.isNotEmpty ? location : serviceName,
    url: url,
  );
}

/// Adds [server] to [servers], replacing an entry with the same id in place
/// so the discovery order stays stable.
List<DiscoveredServer> addDiscovered(
  List<DiscoveredServer> servers,
  DiscoveredServer server,
) {
  final index = servers.indexWhere((s) => s.id == server.id);
  if (index < 0) return [...servers, server];
  return [...servers]..[index] = server;
}

String? _normalized(String? value) {
  if (value == null || value.trim().isEmpty) return null;
  try {
    return normalizeServerAddress(value).toString();
  } on FormatException {
    return null;
  }
}

String? _fromAddress(List<String> addresses, String? hostname, int port) {
  final parsed = [for (final a in addresses) ?InternetAddress.tryParse(a)];
  final ipv4 = parsed
      .where((a) => a.type == InternetAddressType.IPv4)
      .firstOrNull;
  final name = hostname?.replaceFirst(RegExp(r'\.$'), '');
  // IPv4 first: `.local` names do not resolve on every OS, and IPv6
  // link-local addresses need a zone id.
  final host =
      ipv4?.address ??
      (name != null && name.isNotEmpty ? name : null) ??
      parsed.firstOrNull?.address;
  if (host == null) return null;
  return Uri(scheme: 'http', host: host, port: port).toString();
}
