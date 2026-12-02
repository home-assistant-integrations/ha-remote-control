import 'dart:async';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/foundation.dart' show debugPrint, listEquals;

import '../ha/discovery.dart';
import 'errors.dart';

/// [HaDiscovery] over the platform's native mDNS service (NsdManager,
/// Bonjour, Windows DNS-SD, Avahi) via `bonsoir`.
class BonsoirHaDiscovery implements HaDiscovery {
  const BonsoirHaDiscovery();

  @override
  Stream<List<DiscoveredServer>> browse() {
    late final StreamController<List<DiscoveredServer>> controller;
    BonsoirDiscovery? discovery;
    StreamSubscription<BonsoirDiscoveryEvent>? events;
    var servers = const <DiscoveredServer>[];
    var cancelled = false;

    void unavailable(Object error) {
      debugPrint('mDNS discovery failed: $error');
      if (!controller.isClosed) {
        controller.addError(const DiscoveryUnavailable());
      }
    }

    void add(BonsoirService service) {
      final server = discoveredServerFrom(
        serviceName: service.name,
        attributes: service.attributes,
        hostAddresses: service.hostAddresses,
        hostname: service.hostname,
        port: service.port,
      );
      if (server == null || controller.isClosed) return;
      final next = addDiscovered(servers, server);
      if (listEquals(next, servers)) return;
      servers = next;
      controller.add(servers);
    }

    Future<void> start() async {
      try {
        final d = discovery = BonsoirDiscovery(
          type: haServiceType,
          printLogs: false,
        );
        await d.initialize();
        if (cancelled) return;
        events = d.eventStream!.listen((event) {
          switch (event) {
            case BonsoirDiscoveryServiceFoundEvent(:final service):
              unawaited(
                service.resolve(d.serviceResolver).catchError((Object e) {
                  debugPrint('mDNS resolve failed: $e');
                }),
              );
            case BonsoirDiscoveryServiceResolvedEvent(:final service):
              add(service);
            case BonsoirDiscoveryServiceUpdatedEvent(:final service):
              if (service.port > 0) add(service);
            default:
              // Lost services stay listed: the user may have selected one.
              break;
          }
        }, onError: unavailable);
        await d.start();
      } on Object catch (e) {
        unavailable(e);
      }
    }

    Future<void> stop() async {
      cancelled = true;
      await events?.cancel();
      final d = discovery;
      if (d != null && d.isReady && !d.isStopped) {
        try {
          await d.stop();
        } on Object catch (e) {
          debugPrint('mDNS stop failed: $e');
        }
      }
    }

    controller = StreamController<List<DiscoveredServer>>(
      onListen: () => unawaited(start()),
      onCancel: stop,
    );
    return controller.stream;
  }
}
