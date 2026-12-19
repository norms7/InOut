import '../core/security/secure_storage_service.dart';
import '../data_sources/local/local_database_manager.dart';
import '../services/auth_service.dart';
import '../services/seed_bootstrap_service.dart';
import '../sync/sync_engine.dart';

class AuthRepository {
  final AuthService _authService;
  final LocalDatabaseManager _dbManager;
  final SeedBootstrapService _seedBootstrapService;
  final SecureStorageService _secureStorage;
  final SyncEngine _syncEngine;

  AuthRepository({
    required AuthService authService,
    required LocalDatabaseManager dbManager,
    required SeedBootstrapService seedBootstrapService,
    required SecureStorageService secureStorage,
    required SyncEngine syncEngine,
  })  : _authService = authService,
        _dbManager = dbManager,
        _seedBootstrapService = seedBootstrapService,
        _secureStorage = secureStorage,
        _syncEngine = syncEngine;

  Future<AuthSessionSnapshot?> restoreOfflineOrOnlineSession() async {
    final snapshot = await _syncEngine.withAccountTransition(() async {
      final candidate = await _authService.checkExistingSession();
      if (candidate == null || candidate.requiresReauth) return candidate;
      await _dbManager.openForUser(candidate.userId);
      return candidate;
    });
    if (snapshot == null || snapshot.requiresReauth) {
      return snapshot;
    }

    if (!snapshot.isOfflineSession) {
      await _syncEngine.syncNow(userId: snapshot.userId);
    }
    return snapshot;
  }

  Future<AuthSessionSnapshot> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final snapshot = await _syncEngine.withAccountTransition(() async {
      final authenticated = await _authService.registerOnline(
        fullName: fullName,
        email: email,
        password: password,
      );
      await _dbManager.openForUser(authenticated.userId);
      return authenticated;
    });
    final db = _dbManager.database;
    await _syncEngine.syncNow(userId: snapshot.userId);
    await _seedBootstrapService.ensureMinimumLocalDefaults(
      db,
      userId: snapshot.userId,
      fullName: snapshot.fullName ?? fullName,
      email: snapshot.email,
      initials: _initials(snapshot.fullName ?? fullName),
    );
    await _syncEngine.syncNow(userId: snapshot.userId);
    return snapshot;
  }

  Future<AuthSessionSnapshot> signIn({
    required String email,
    required String password,
  }) async {
    final snapshot = await _syncEngine.withAccountTransition(() async {
      final authenticated = await _authService.signInOnline(
        email: email,
        password: password,
      );
      await _dbManager.openForUser(authenticated.userId);
      return authenticated;
    });
    final db = _dbManager.database;
    await _syncEngine.syncNow(userId: snapshot.userId);
    await _seedBootstrapService.ensureMinimumLocalDefaults(
      db,
      userId: snapshot.userId,
      fullName: snapshot.fullName ?? snapshot.email.split('@').first,
      email: snapshot.email,
      initials: _initials(snapshot.fullName ?? snapshot.email),
    );
    return snapshot;
  }

  Future<void> resetPassword(String email) =>
      _authService.sendPasswordReset(email);

  Future<void> signOut({bool flushPendingIfOnline = true}) async {
    final activeUserId = _dbManager.activeUserId;
    if (flushPendingIfOnline && activeUserId != null && _dbManager.isOpen) {
      await _syncEngine.syncNow(userId: activeUserId);
    }
    late int pending;
    await _syncEngine.withAccountTransition(() async {
      pending = await _syncEngine.getPendingCount();
      try {
        await _authService.signOut();
      } finally {
        await _dbManager.close();
      }
    });
    if (pending == 0) {
      // Clear last user pointer when no unsynced outbox items remain
      await _secureStorage.delete(SecureStorageService.lastUserIdKey);
    }
  }

  static String _initials(String name) {
    final parts =
        name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    if (name.trim().length >= 2) {
      return name.trim().substring(0, 2).toUpperCase();
    }
    return 'IO';
  }
}
