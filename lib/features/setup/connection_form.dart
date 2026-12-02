import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../../core/app_config.dart';
import '../../core/errors.dart';
import '../../core/server_address.dart';
import '../../ha/discovery.dart';
import '../../ui/app_button.dart';
import '../../ui/app_picker.dart';
import '../../ui/app_progress.dart';
import '../../ui/app_text_field.dart';
import '../../ui/flutter_ui.dart';
import '../../ui/platform_style.dart';

/// How long to search before hinting that no server was found.
const discoverySearchTimeout = Duration(seconds: 5);

/// Server (picked from instances discovered on the local network, or
/// entered manually), user name, password and dashboard; verifies the values
/// against Home Assistant and saves them only when verification succeeds.
class ConnectionForm extends ConsumerStatefulWidget {
  const ConnectionForm({
    super.key,
    required this.initial,
    required this.submitLabel,
    this.initialError,
    this.onSaved,
  });

  final AppConfig initial;
  final String submitLabel;
  final String? initialError;
  final VoidCallback? onSaved;

  @override
  ConsumerState<ConnectionForm> createState() => _ConnectionFormState();
}

class _ConnectionFormState extends ConsumerState<ConnectionForm> {
  final _formKey = GlobalKey<FormState>();

  /// Picker value meaning "Enter address manually".
  static const _manual = '#manual';

  late final _server = TextEditingController(text: widget.initial.serverUrl);
  late final _user = TextEditingController(text: widget.initial.username);
  late final _password = TextEditingController(text: widget.initial.password);
  late final _dashboard = TextEditingController(
    text: widget.initial.dashboardName,
  );

  late String? _error = widget.initialError;
  bool _busy = false;

  /// Selected picker value: a server URL, [_manual], or `null` while nothing
  /// is selected. The stored server starts selected.
  late String? _choice = widget.initial.serverUrl.isEmpty
      ? null
      : widget.initial.serverUrl;
  String? _choiceError;
  bool _searchTimedOut = false;
  bool _discoveryFailed = false;
  late final Timer _searchTimer;

  @override
  void initState() {
    super.initState();
    _searchTimer = Timer(discoverySearchTimeout, () {
      if (mounted) setState(() => _searchTimedOut = true);
    });
  }

  @override
  void dispose() {
    _searchTimer.cancel();
    _server.dispose();
    _user.dispose();
    _password.dispose();
    _dashboard.dispose();
    super.dispose();
  }

  static bool _isInsecure(String text) {
    try {
      return isInsecure(normalizeServerAddress(text));
    } on FormatException {
      return false;
    }
  }

  static String? _required(String value, String what) =>
      value.trim().isEmpty ? '$what is required' : null;

  static String? _validateServer(String value) {
    final missing = _required(value, 'Server address');
    if (missing != null) return missing;
    try {
      normalizeServerAddress(value);
      return null;
    } on FormatException catch (e) {
      return e.message;
    }
  }

  bool get _isManual => _choice == _manual;

  /// The server text to verify: the picked URL or the manual address.
  String get _serverText => _isManual ? _server.text : (_choice ?? '');

  void _select(String value) => setState(() {
    _choice = value;
    _choiceError = null;
  });

  /// Auto-selects the first discovered server while nothing is selected;
  /// switches to manual entry when the network cannot be browsed.
  void _onDiscovery(
    AsyncValue<List<DiscoveredServer>>? _,
    AsyncValue<List<DiscoveredServer>> next,
  ) {
    if (next.hasError && !_discoveryFailed) {
      setState(() {
        _discoveryFailed = true;
        _choice ??= _manual;
      });
      return;
    }
    final servers = next.value ?? const [];
    if (_choice == null && servers.isNotEmpty) _select(servers.first.url);
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() {
      _error = null;
      _choiceError = _choice == null ? 'Select a Home Assistant server' : null;
    });
    final fieldsValid = _formKey.currentState!.validate();
    if (_choiceError != null || !fieldsValid) return;

    final config = AppConfig(
      serverUrl: normalizeServerAddress(_serverText).toString(),
      username: _user.text.trim(),
      password: _password.text,
      dashboardName: _dashboard.text.trim(),
    );
    setState(() => _busy = true);
    try {
      final tokens = await ref.read(connectionVerifierProvider).verify(config);
      await ref.read(configProvider.notifier).save(config, tokens);
      if (!mounted) return;
      widget.onSaved?.call();
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } on Object catch (e) {
      if (mounted) setState(() => _error = 'Unexpected error: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Stored server first, then discovered servers in discovery order, then
  /// manual entry.
  List<AppPickerItem<String>> _items(List<DiscoveredServer> discovered) {
    String label(DiscoveredServer s) => '${s.name} — ${s.url}';
    final stored = widget.initial.serverUrl;
    final storedMatch = discovered.where((s) => s.url == stored).firstOrNull;
    return [
      if (stored.isNotEmpty)
        AppPickerItem(
          label: storedMatch != null ? label(storedMatch) : stored,
          value: stored,
        ),
      for (final s in discovered)
        if (s.url != stored) AppPickerItem(label: label(s), value: s.url),
      const AppPickerItem(label: 'Enter address manually…', value: _manual),
    ];
  }

  String? get _discoveryHint {
    if (_discoveryFailed) return const DiscoveryUnavailable().message;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(discoveredServersProvider, _onDiscovery);
    final discovered = ref.watch(discoveredServersProvider).value ?? const [];
    final nothingFound = discovered.isEmpty && !_discoveryFailed;
    final insecure = _isInsecure(_serverText);
    final hint =
        _discoveryHint ??
        (nothingFound && _searchTimedOut
            ? 'No Home Assistant server found on this network.'
            : null);

    final cupertino = PlatformStyle.of(context).isCupertino;
    final errorColor = cupertino
        ? CupertinoColors.systemRed.resolveFrom(context)
        : Theme.of(context).colorScheme.error;
    final warningColor = cupertino
        ? CupertinoColors.systemOrange.resolveFrom(context)
        : Colors.orange.shade800;
    final hintColor = cupertino
        ? CupertinoColors.secondaryLabel.resolveFrom(context)
        : Theme.of(context).colorScheme.onSurfaceVariant;

    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppPicker<String>(
              key: const Key('server-picker'),
              label: 'Home Assistant server',
              placeholder: nothingFound && !_searchTimedOut
                  ? 'Searching for Home Assistant…'
                  : 'Select a server',
              items: _items(discovered),
              value: _choice,
              onChanged: _select,
              enabled: !_busy,
            ),
            if (_choiceError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _choiceError!,
                  style: TextStyle(color: errorColor, fontSize: 13),
                ),
              ),
            if (hint != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  hint,
                  key: const Key('discovery-hint'),
                  style: TextStyle(color: hintColor, fontSize: 13),
                ),
              ),
            if (_isManual) ...[
              const SizedBox(height: 16),
              AppTextField(
                controller: _server,
                label: 'Home Assistant address',
                placeholder: 'homeassistant.local or https://ha.example.com',
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.next,
                validator: _validateServer,
                // Rebuild so the HTTP warning follows the typed address.
                onChanged: (_) => setState(() {}),
                enabled: !_busy,
              ),
            ],
            if (insecure)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  key: const Key('http-warning'),
                  children: [
                    Icon(
                      cupertino
                          ? CupertinoIcons.exclamationmark_triangle
                          : Icons.warning_amber,
                      color: warningColor,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'This address uses http://. Your password will be '
                        'sent unencrypted.',
                        style: TextStyle(color: warningColor, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _user,
              label: 'User name',
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username],
              validator: (v) => _required(v, 'User name'),
              enabled: !_busy,
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _password,
              label: 'Password',
              obscureText: true,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.password],
              validator: (v) => v.isEmpty ? 'Password is required' : null,
              enabled: !_busy,
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _dashboard,
              label: 'Dashboard',
              placeholder: 'URL path or title, e.g. dashboard-remotes',
              textInputAction: TextInputAction.done,
              validator: (v) => _required(v, 'Dashboard'),
              enabled: !_busy,
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Text(
                  _error!,
                  key: const Key('form-error'),
                  style: TextStyle(color: errorColor),
                ),
              ),
            const SizedBox(height: 24),
            if (_busy)
              const SizedBox(height: 48, child: AppProgress())
            else
              AppButton(label: widget.submitLabel, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
