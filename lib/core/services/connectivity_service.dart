import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

import '../helpers/logger.dart';

/// Connection status as the UI cares about it.
enum NetworkStatus {
  online,
  offline;

  bool get isOnline => this == NetworkStatus.online;
  bool get isOffline => this == NetworkStatus.offline;
}

/// Watches device connectivity and exposes it as a broadcast stream.
///
/// Caveat worth stating plainly: `connectivity_plus` reports whether a network
/// *interface* is up, not whether the internet is actually reachable. A device
/// on captive-portal Wi-Fi reads as `online`. The repositories therefore treat
/// this as a hint for the offline banner and a cheap pre-check — never as a
/// guarantee, which is why every remote call still has its own error path.
class ConnectivityService {
  ConnectivityService._();

  static final ConnectivityService instance = ConnectivityService._();

  final Connectivity _connectivity = Connectivity();
  final StreamController<NetworkStatus> _controller =
      StreamController<NetworkStatus>.broadcast();

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  NetworkStatus _status = NetworkStatus.online;

  /// Last known status. Defaults to `online` so the very first frame does not
  /// flash an offline banner before the platform channel has answered.
  NetworkStatus get status => _status;
  bool get isOnline => _status.isOnline;
  bool get isOffline => _status.isOffline;

  Stream<NetworkStatus> get onStatusChange => _controller.stream;

  Future<void> init() async {
    try {
      _status = _map(await _connectivity.checkConnectivity());

      _subscription = _connectivity.onConnectivityChanged.listen(
        (List<ConnectivityResult> results) {
          final NetworkStatus next = _map(results);
          if (next == _status) return; // Filter duplicate platform events.
          _status = next;
          Log.i('Network -> ${next.name}');
          _controller.add(next);
        },
        onError: (Object error) => Log.w('Connectivity stream error: $error'),
      );
    } on Object catch (error) {
      // Desktop and some emulators can fail here. Assuming "online" is the
      // safer default: a false offline banner is more damaging than a failed
      // request that already has its own error handling.
      Log.w('Connectivity unavailable, assuming online: $error');
      _status = NetworkStatus.online;
    }
  }

  NetworkStatus _map(List<ConnectivityResult> results) =>
      results.any((ConnectivityResult r) => r != ConnectivityResult.none)
          ? NetworkStatus.online
          : NetworkStatus.offline;

  Future<void> dispose() async {
    await _subscription?.cancel();
    await _controller.close();
  }
}
