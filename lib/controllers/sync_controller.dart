import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/error_mapper.dart';
import '../data_sources/remote/sync_remote_api.dart';
import '../services/connectivity_service.dart';
import '../sync/sync_engine.dart';

class SyncController extends ChangeNotifier {
  final SyncEngine _syncEngine;
  final ConnectivityService _connectivity;
  final SyncRemoteApi? _syncRemoteApi;

  StreamSubscription<bool>? _connectivitySub;
  String? _activeUserId;
  Future<void> Function(String userId)? _onDataPulled;

  bool _isSyncing = false;
  bool _isOnline = false;
  int _pendingCount = 0;
  String? _lastSyncedAt;
  String? _lastError;
  bool _requiresReauth = false;

  SyncController({
    required SyncEngine syncEngine,
    required ConnectivityService connectivity,
    SyncRemoteApi? syncRemoteApi,
  })  : _syncEngine = syncEngine,
        _connectivity = connectivity,
        _syncRemoteApi = syncRemoteApi;

  bool get isSyncing => _isSyncing;
  bool get isOnline => _isOnline;
  int get pendingCount => _pendingCount;
  String? get lastSyncedAt => _lastSyncedAt;
  String? get lastError => _lastError;
  bool get requiresReauth => _requiresReauth;

  void attachDataPulledCallback(Future<void> Function(String userId) callback) {
    _onDataPulled = callback;
  }

  Future<void> bindUser(String userId) async {
    _activeUserId = userId;
    _requiresReauth = false;
    _lastError = null;

    _connectivity.startMonitoring();
    _connectivitySub ??= _connectivity.onStatusChanged.listen((online) {
      _isOnline = online;
      notifyListeners();
      if (online && _activeUserId != null) {
        triggerSync();
      }
    });

    _isOnline = await _connectivity.hasInternetConnection();
    await refreshStatus();
  }

  Future<void> refreshStatus() async {
    _pendingCount = await _syncEngine.getPendingCount();
    _lastSyncedAt = await _syncEngine.getLastSyncedAt();
    notifyListeners();
  }

  Future<SyncResult?> triggerSync({
    bool biometricEnabled = true,
    bool pinEnabled = true,
  }) async {
    final userId = _activeUserId;
    if (userId == null) return null;

    _isSyncing = true;
    _lastError = null;
    notifyListeners();

    final result = await _syncEngine.syncNow(
      userId: userId,
      biometricEnabled: biometricEnabled,
      pinEnabled: pinEnabled,
    );

    _isSyncing = false;
    _pendingCount = result.pendingRemaining;
    _lastSyncedAt = await _syncEngine.getLastSyncedAt();
    _requiresReauth = result.requiresReauth;
    _lastError = result.errorMessage;
    _isOnline = !result.skippedOffline;
    notifyListeners();

    if (result.pulledCount > 0 && _onDataPulled != null) {
      await _onDataPulled!(userId);
    }
    return result;
  }

  Future<Map<String, dynamic>> exportUserData() async {
    final api = _syncRemoteApi;
    if (api == null) {
      throw StateError('Cloud export is unavailable in offline preview mode.');
    }
    try {
      return await api.exportUserData();
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> deleteUserAccount() async {
    final api = _syncRemoteApi;
    if (api == null) {
      throw StateError('Account deletion is unavailable in offline preview mode.');
    }
    try {
      await api.deleteUserAccount();
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  void unbind() {
    _activeUserId = null;
    _isSyncing = false;
    _pendingCount = 0;
    _lastSyncedAt = null;
    _lastError = null;
    _requiresReauth = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _connectivitySub?.cancel();
    _connectivitySub = null;
    super.dispose();
  }
}
