import '../dashboard/remote_model.dart';
import '../ha/ha_api.dart';

/// Sends button actions to Home Assistant, strictly in press order.
class CommandExecutor {
  CommandExecutor(this.api);

  final HaApi api;
  Future<void> _tail = Future.value();

  /// Queues [action]. The returned future completes when Home Assistant has
  /// confirmed it, or fails with a typed error. [NoAction] sends nothing.
  Future<void> execute(ButtonAction action) {
    final Future<void> Function() send;
    switch (action) {
      case NoAction():
        return Future.value();
      case ServiceAction(
        :final domain,
        :final service,
        :final data,
        :final target,
      ):
        send = () =>
            api.callService(domain, service, data: data, target: target);
      case ToggleAction(:final entityId):
        send = () => api.callService(
          'homeassistant',
          'toggle',
          target: {'entity_id': entityId},
        );
    }
    final result = _tail.then((_) => send());
    _tail = result.then((_) {}, onError: (Object _) {});
    return result;
  }
}
