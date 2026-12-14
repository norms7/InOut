import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/services.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';

class ConnectivityService {
  final Connectivity _connectivity;
  final InternetConnection _internetChecker;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  final _controller = StreamController<bool>.broadcast();
  bool _lastOnline = false;

  ConnectivityService({
    Connectivity? connectivity,
    InternetConnection? internetChecker,
  })  : _connectivity = connectivity ?? Connectivity(),
        _internetChecker = internetChecker ?? InternetConnection();

  bool get lastKnownOnline => _lastOnline;
  Stream<bool> get onStatusChanged => _controller.stream;

  void startMonitoring() {
    if (_sub != null) return;
    try {
      _sub = _connectivity.onConnectivityChanged.listen((_) async {
        final online = await hasInternetConnection();
        if (online != _lastOnline) {
          _lastOnline = online;
          if (!_controller.isClosed) {
            _controller.add(online);
          }
        }
      });
    } on MissingPluginException {
      // Safe fallback when running in widget/unit test environment
    } on PlatformException {
      // Safe fallback when platform channel unavailable
    }
  }

  Future<bool> hasInternetConnection() async {
    try {
      final results = await _connectivity.checkConnectivity();
      if (results.every((r) => r == ConnectivityResult.none)) {
        _lastOnline = false;
        return false;
      }
      final reachable = await _internetChecker.hasInternetAccess;
      _lastOnline = reachable;
      return reachable;
    } on MissingPluginException {
      _lastOnline = false;
      return false;
    } on PlatformException {
      _lastOnline = false;
      return false;
    }
  }

  Future<void> dispose() async {
    await _sub?.cancel();
    _sub = null;
    await _controller.close();
  }
}
