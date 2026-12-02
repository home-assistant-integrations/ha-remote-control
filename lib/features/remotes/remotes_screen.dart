import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../app/providers.dart';
import '../../core/errors.dart';
import '../../dashboard/remote_model.dart';
import '../../ui/app_button.dart';
import '../../ui/app_menu.dart';
import '../../ui/app_notification.dart';
import '../../ui/app_progress.dart';
import '../../ui/app_refresh.dart';
import '../../ui/app_scaffold.dart';
import '../../ui/flutter_ui.dart';
import '../../ui/platform_style.dart';
import '../setup/settings_screen.dart';
import 'remote_view.dart';

/// Reload the dashboard after this long in the background.
const Duration staleAfterBackground = Duration(minutes: 10);

const String _lastRemoteKey = 'last_remote';

/// One page per remote; swipe, menu or ←/→ to switch.
class RemotesScreen extends ConsumerStatefulWidget {
  const RemotesScreen({super.key});

  @override
  ConsumerState<RemotesScreen> createState() => _RemotesScreenState();
}

class _RemotesScreenState extends ConsumerState<RemotesScreen> {
  PageController? _pages;
  List<Remote>? _shownRemotes;
  String? _currentName;
  bool _restoredLast = false;
  DateTime? _hiddenAt;
  late final AppLifecycleListener _lifecycle;
  bool _settingsOpen = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onHide: _onHide, onShow: _onShow);
    SharedPreferences.getInstance().then((prefs) {
      if (!mounted) return;
      setState(() {
        _currentName ??= prefs.getString(_lastRemoteKey);
        _restoredLast = true;
      });
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _pages?.dispose();
    super.dispose();
  }

  void _onHide() {
    _hiddenAt = DateTime.now();
    ref.read(connectionProvider)?.close();
  }

  void _onShow() {
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    if (hiddenAt != null &&
        DateTime.now().difference(hiddenAt) > staleAfterBackground) {
      _reload();
    }
  }

  Future<void> _reload() => ref.read(remotesProvider.notifier).reload();

  Future<void> _openSettings({String? error}) async {
    if (_settingsOpen) return;
    _settingsOpen = true;
    try {
      await SettingsScreen.open(context, errorMessage: error);
    } finally {
      _settingsOpen = false;
    }
  }

  /// (Re)creates the page controller when a new remote list arrives, keeping
  /// the current (or last used) remote selected if it still exists.
  PageController _controllerFor(List<Remote> remotes) {
    if (_pages != null && identical(remotes, _shownRemotes)) return _pages!;
    final index = remotes.indexWhere((r) => r.name == _currentName);
    final old = _pages;
    if (old != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    }
    _shownRemotes = remotes;
    _currentName = remotes.isEmpty ? null : remotes[index < 0 ? 0 : index].name;
    return _pages = PageController(initialPage: index < 0 ? 0 : index);
  }

  void _onPageChanged(List<Remote> remotes, int index) {
    setState(() => _currentName = remotes[index].name);
    SharedPreferences.getInstance().then(
      (prefs) => prefs.setString(_lastRemoteKey, remotes[index].name),
    );
  }

  void _goTo(List<Remote> remotes, int index) {
    if (index < 0 || index >= remotes.length) return;
    final pages = _pages;
    if (pages == null || !pages.hasClients) return;
    pages.animateToPage(
      index,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  int _currentIndex(List<Remote> remotes) {
    final i = remotes.indexWhere((r) => r.name == _currentName);
    return i < 0 ? 0 : i;
  }

  Future<void> _press(ButtonNode button, ButtonAction action) =>
      _run(button.name, action);

  Future<bool> _select(SelectNode node, String option) =>
      _run(node.name, node.actionFor(option));

  /// Sends [action]; shows errors labelled with [label]. Returns whether it
  /// succeeded.
  Future<bool> _run(String label, ButtonAction action) async {
    final executor = ref.read(commandExecutorProvider);
    if (executor == null) return false;
    try {
      await executor.execute(action);
      return true;
    } on InvalidCredentials catch (e) {
      if (mounted) await _openSettings(error: e.message);
    } on AppException catch (e) {
      if (mounted) AppNotification.error(context, '$label: ${e.message}');
    } on Object catch (e) {
      if (mounted) AppNotification.error(context, '$label: $e');
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(remotesProvider, (_, next) {
      final error = next.error;
      if (error is InvalidCredentials && !next.isLoading) {
        _openSettings(error: error.message);
      }
    });

    final async = ref.watch(remotesProvider);
    final remotes = async.value;
    final cupertino = PlatformStyle.of(context).isCupertino;

    final Widget body;
    if (async.hasError && !async.isLoading) {
      body = _Message(
        text: _errorText(async.error!),
        action: AppButton(label: 'Retry', onPressed: _reload),
        secondary: AppButton(
          label: 'Settings',
          variant: AppButtonVariant.plain,
          onPressed: () => _openSettings(),
        ),
      );
    } else if (remotes == null || !_restoredLast) {
      body = const AppProgress();
    } else if (remotes.isEmpty) {
      body = _Message(
        text:
            'No remotes found in this dashboard. Add views with button cards '
            'in Home Assistant.',
        action: AppButton(label: 'Reload', onPressed: _reload),
      );
    } else {
      body = _pager(remotes);
    }

    final hasRemotes =
        remotes != null &&
        remotes.isNotEmpty &&
        _restoredLast &&
        !async.hasError;
    return AppScaffold(
      title: hasRemotes ? null : 'HA Remote',
      titleWidget: hasRemotes ? _selector(remotes, cupertino) : null,
      actions: [
        AppBarActionSpec(
          icon: Icons.refresh,
          cupertinoIcon: CupertinoIcons.refresh,
          label: 'Reload',
          onPressed: _reload,
        ),
        AppBarActionSpec(
          icon: Icons.settings,
          cupertinoIcon: CupertinoIcons.gear,
          label: 'Settings',
          onPressed: () => _openSettings(),
        ),
      ],
      body: body,
    );
  }

  Widget _selector(List<Remote> remotes, bool cupertino) {
    final current = remotes[_currentIndex(remotes)].name;
    return AppMenu<int>(
      title: 'Remotes',
      items: [
        for (final (i, r) in remotes.indexed)
          AppMenuItem(label: r.name, value: i, selected: r.name == current),
      ],
      onSelected: (i) => _goTo(remotes, i),
      child: Row(
        key: const Key('remote-selector'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(current, overflow: TextOverflow.ellipsis)),
          const SizedBox(width: 4),
          Icon(
            cupertino ? CupertinoIcons.chevron_down : Icons.arrow_drop_down,
            size: cupertino ? 16 : 24,
          ),
        ],
      ),
    );
  }

  Widget _pager(List<Remote> remotes) {
    final controller = _controllerFor(remotes);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _goTo(remotes, _currentIndex(remotes) - 1),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _goTo(remotes, _currentIndex(remotes) + 1),
      },
      child: Focus(
        autofocus: true,
        child: PageView.builder(
          key: ObjectKey(remotes),
          controller: controller,
          itemCount: remotes.length,
          onPageChanged: (i) => _onPageChanged(remotes, i),
          itemBuilder: (_, i) => AppRefresh(
            onRefresh: _reload,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: remoteMaxWidth),
                child: RemoteNodeView(
                  node: remotes[i].root,
                  onPress: _press,
                  onSelect: _select,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _errorText(Object error) =>
      error is AppException ? error.message : 'Unexpected error: $error';
}

class _Message extends StatelessWidget {
  const _Message({required this.text, required this.action, this.secondary});

  final String text;
  final Widget action;
  final Widget? secondary;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(text, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              action,
              if (secondary != null) ...[const SizedBox(height: 8), secondary!],
            ],
          ),
        ),
      ),
    );
  }
}
