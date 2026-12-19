import '../config/app_constants.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../core/security/secure_storage_service.dart';
import '../data_sources/remote/auth_remote_api.dart';
import '../data_sources/remote/supabase_client_provider.dart';
import 'connectivity_service.dart';

class AuthSessionSnapshot {
  final String userId;
  final String email;
  final String? fullName;
  final bool isOfflineSession;
  final bool requiresReauth;

  const AuthSessionSnapshot({
    required this.userId,
    required this.email,
    this.fullName,
    this.isOfflineSession = false,
    this.requiresReauth = false,
  });
}

class AuthService {
  final AuthRemoteApi _authRemoteApi;
  final ConnectivityService _connectivity;
  final SecureStorageService _secureStorage;

  AuthService({
    required AuthRemoteApi authRemoteApi,
    required ConnectivityService connectivity,
    required SecureStorageService secureStorage,
  })  : _authRemoteApi = authRemoteApi,
        _connectivity = connectivity,
        _secureStorage = secureStorage;

  static bool isOfflineSessionValid({
    required DateTime? lastOnlineVerifiedAt,
    required DateTime now,
  }) {
    if (lastOnlineVerifiedAt == null) return false;
    final age = now.toUtc().difference(lastOnlineVerifiedAt.toUtc());
    return !age.isNegative &&
        age <= Duration(days: AppConstants.offlineGraceDays);
  }

  Future<AuthSessionSnapshot?> checkExistingSession() async {
    if (!SupabaseClientProvider.isInitialized) return null;

    final lastUserId = await _secureStorage.getLastUserId();
    final session = _authRemoteApi.currentSession;
    if (lastUserId == null || lastUserId.isEmpty || session == null) {
      return null;
    }
    if (session.user.id != lastUserId) {
      return AuthSessionSnapshot(
        userId: lastUserId,
        email: session.user.email ?? '',
        requiresReauth: true,
      );
    }

    final online = await _connectivity.hasInternetConnection();
    if (!online) {
      final lastVerified = await _secureStorage.getLastOnlineVerifiedAt();
      if (!isOfflineSessionValid(
        lastOnlineVerifiedAt: lastVerified,
        now: DateTime.now().toUtc(),
      )) {
        return AuthSessionSnapshot(
          userId: lastUserId,
          email: session.user.email ?? '',
          isOfflineSession: true,
          requiresReauth: true,
        );
      }
      return AuthSessionSnapshot(
        userId: lastUserId,
        email: session.user.email ?? '',
        fullName: session.user.userMetadata?['full_name'] as String?,
        isOfflineSession: true,
      );
    }

    if (session.isExpired) {
      try {
        final refreshed = await _authRemoteApi.refreshSession();
        final user = refreshed.user ?? session.user;
        await _secureStorage.setLastOnlineVerifiedAt(DateTime.now().toUtc());
        return AuthSessionSnapshot(
          userId: user.id,
          email: user.email ?? '',
          fullName: user.userMetadata?['full_name'] as String?,
        );
      } catch (e) {
        final mapped = ErrorMapper.map(e);
        if (mapped is AuthException && mapped.requiresReauth) {
          await _secureStorage.clearAuthSessionTokens();
          return AuthSessionSnapshot(
            userId: lastUserId,
            email: session.user.email ?? '',
            requiresReauth: true,
          );
        }
      }
    }

    await _secureStorage.setLastOnlineVerifiedAt(DateTime.now().toUtc());
    return AuthSessionSnapshot(
      userId: session.user.id,
      email: session.user.email ?? '',
      fullName: session.user.userMetadata?['full_name'] as String?,
    );
  }

  Future<AuthSessionSnapshot> registerOnline({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final online = await _connectivity.hasInternetConnection();
    if (!online) {
      throw const OnlineRequiredException();
    }

    try {
      final res = await _authRemoteApi.signUp(
        fullName: fullName,
        email: email,
        password: password,
      );
      final user = res.user;
      if (user == null || res.session == null) {
        throw const AuthException(
          'Account registration did not return an active session. Confirm '
          'your email if required, then sign in before using cloud sync.',
          code: 'signup_incomplete',
        );
      }
      await _secureStorage.setLastUserId(user.id);
      await _secureStorage.setLastOnlineVerifiedAt(DateTime.now().toUtc());
      return AuthSessionSnapshot(
        userId: user.id,
        email: user.email ?? email.trim(),
        fullName: fullName.trim(),
      );
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<AuthSessionSnapshot> signInOnline({
    required String email,
    required String password,
  }) async {
    final online = await _connectivity.hasInternetConnection();
    if (!online) {
      throw const OnlineRequiredException(
        'Internet connection is required to sign in for the first time on this device.',
      );
    }

    try {
      final res = await _authRemoteApi.signIn(
        email: email,
        password: password,
      );
      final user = res.user;
      if (user == null) {
        throw const AuthException(
          'Invalid email or password.',
          code: 'invalid_credentials',
        );
      }
      if (res.session == null) {
        throw const AuthException(
          'Sign-in did not return an active cloud session. Please try again.',
          code: 'signin_incomplete',
        );
      }
      await _secureStorage.setLastUserId(user.id);
      await _secureStorage.setLastOnlineVerifiedAt(DateTime.now().toUtc());
      return AuthSessionSnapshot(
        userId: user.id,
        email: user.email ?? email.trim(),
        fullName: user.userMetadata?['full_name'] as String?,
      );
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> sendPasswordReset(String email) async {
    final online = await _connectivity.hasInternetConnection();
    if (!online) {
      throw const NetworkException(
        'Connect to the internet to request a password reset email.',
      );
    }
    try {
      await _authRemoteApi.resetPassword(email);
    } catch (e) {
      throw ErrorMapper.map(e);
    }
  }

  Future<void> signOut() async {
    try {
      if (SupabaseClientProvider.isInitialized &&
          await _connectivity.hasInternetConnection()) {
        await _authRemoteApi.signOut();
      }
    } finally {
      await _secureStorage.clearAuthSessionTokens();
    }
  }
}
