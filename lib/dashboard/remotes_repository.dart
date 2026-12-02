import 'dart:convert';

import '../core/errors.dart';
import '../ha/ha_api.dart';
import 'dashboard_parser.dart';
import 'i18n_catalogue.dart';
import 'remote_model.dart';

/// Result of resolving a user-entered dashboard name.
sealed class DashboardRef {
  const DashboardRef();
}

/// The default dashboard (`url_path: null`).
final class DefaultDashboard extends DashboardRef {
  const DefaultDashboard();
}

/// A dashboard found in the dashboard list.
final class ListedDashboard extends DashboardRef {
  const ListedDashboard(this.urlPath);
  final String urlPath;
}

/// The list was unavailable; the name is tried directly as `url_path`.
final class UnverifiedDashboard extends DashboardRef {
  const UnverifiedDashboard(this.urlPath);
  final String urlPath;
}

/// Resolves [name] against [dashboards] (case-insensitive): URL path first,
/// then title; `default`/`lovelace` mean the default dashboard. With
/// `dashboards == null` (list unavailable) the name is used as URL path.
DashboardRef resolveDashboard(String name, List<DashboardInfo>? dashboards) {
  final wanted = name.trim().toLowerCase();
  if (wanted == 'default' || wanted == 'lovelace') {
    return const DefaultDashboard();
  }
  if (dashboards == null) return UnverifiedDashboard(name.trim());

  for (final d in dashboards) {
    if (d.urlPath.toLowerCase() == wanted) return ListedDashboard(d.urlPath);
  }
  for (final d in dashboards) {
    if (d.title.toLowerCase() == wanted) return ListedDashboard(d.urlPath);
  }
  throw DashboardNotFound(name.trim());
}

/// Downloads a dashboard resource (server-relative or absolute URL);
/// returns `null` on any failure.
typedef ResourceFetcher = Future<String?> Function(String url);

class RemotesRepository {
  RemotesRepository(this.api, {this.fetchResource, this.localeTag = 'en'});

  final HaApi api;

  /// Used for i18n-card modules that are files on the server; `data:` URLs
  /// are decoded without it.
  final ResourceFetcher? fetchResource;

  /// Device language for i18n-card translations, e.g. `de-CH`.
  final String localeTag;

  /// Loads the remotes of dashboard [dashboardName].
  Future<List<Remote>> load(String dashboardName) async {
    List<DashboardInfo>? dashboards;
    try {
      dashboards = await api.listDashboards();
    } on ServiceCallFailed {
      dashboards = null; // e.g. not permitted for this user
    }
    final ref = resolveDashboard(dashboardName, dashboards);

    final Map<String, dynamic> config;
    try {
      config = await api.getLovelaceConfig(switch (ref) {
        DefaultDashboard() => null,
        ListedDashboard(:final urlPath) => urlPath,
        UnverifiedDashboard(:final urlPath) => urlPath,
      });
    } on DashboardNotStored {
      if (ref is UnverifiedDashboard) throw DashboardNotFound(dashboardName);
      rethrow;
    } on ServiceCallFailed {
      if (ref is UnverifiedDashboard) throw DashboardNotFound(dashboardName);
      rethrow;
    }

    Map<String, HaState> states;
    try {
      states = await api.getStates();
    } on ServiceCallFailed {
      states = const {};
    }
    final catalogue = _usesI18nCard(config)
        ? await _loadCatalogue()
        : const <String, Map<String, String>>{};
    return parseDashboard(
      config,
      friendlyNames: {
        for (final MapEntry(:key, :value) in states.entries)
          key: ?value.friendlyName,
      },
      states: states,
      translator: I18nTranslator(catalogue, localeTag),
    );
  }

  static bool _usesI18nCard(Map<String, dynamic> config) =>
      jsonEncode(config).contains('"custom:i18n-card"');

  /// The `CATALOGUE` of the first i18n-card module among the dashboard
  /// resources. Server files are only fetched when their URL mentions
  /// `i18n`, so big unrelated modules are not downloaded. Never throws.
  Future<I18nCatalogue> _loadCatalogue() async {
    try {
      for (final url in await api.listModuleResources()) {
        final String? source;
        final data = url.startsWith('data:') ? Uri.tryParse(url)?.data : null;
        if (data != null) {
          // Without a charset parameter contentAsString() assumes ASCII.
          source = utf8.decode(data.contentAsBytes(), allowMalformed: true);
        } else if (url.toLowerCase().contains('i18n') &&
            fetchResource != null) {
          source = await fetchResource!(url);
        } else {
          continue;
        }
        if (source == null) continue;
        final catalogue = extractI18nCatalogue(source);
        if (catalogue.isNotEmpty) return catalogue;
      }
    } on Object {
      // Labels fall back to readable keys.
    }
    return const {};
  }
}
