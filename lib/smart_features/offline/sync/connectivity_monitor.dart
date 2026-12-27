import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Abstraction over device connectivity state for offline-first workflows.
abstract interface class ConnectivityMonitor {
  Future<bool> isOnline();
  Stream<bool> get onConnectivityChanged;
}

/// Production Android connectivity monitor backed by `connectivity_plus`.
class ConnectivityPlusMonitor implements ConnectivityMonitor {
  ConnectivityPlusMonitor({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Future<bool> isOnline() async {
    final results = await _connectivity.checkConnectivity();
    return _hasNetwork(results);
  }

  @override
  Stream<bool> get onConnectivityChanged {
    return _connectivity.onConnectivityChanged.map(_hasNetwork).distinct();
  }

  static bool _hasNetwork(List<ConnectivityResult> results) {
    if (results.isEmpty) return false;
    return results.any((result) => result != ConnectivityResult.none);
  }
}
