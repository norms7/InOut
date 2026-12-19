import 'package:flutter/foundation.dart';

import '../config/env_config.dart';
import '../core/errors/app_exception.dart';
import '../core/errors/error_mapper.dart';
import '../core/security/biometric_pin_service.dart';
import '../core/utils/validators.dart';
import '../repositories/auth_repository.dart';
import 'finance_controller.dart';
import 'sync_controller.dart';

class AuthController extends ChangeNotifier {
  final AuthRepository? _authRepository;
  final FinanceController _financeController;
  final SyncController? _syncController;
  final BiometricPinService _biometricPinService;

  bool _isBusy = false;
  String? _errorMessage;
  bool _requiresReauth = false;
  bool _isOfflineSession = false;

  AuthController({
    AuthRepository? authRepository,
    required FinanceController financeController,
    SyncController? syncController,
    required BiometricPinService biometricPinService,
  })  : _authRepository = authRepository,
        _financeController = financeController,
        _syncController = syncController,
        _biometricPinService = biometricPinService;

  bool get isBusy => _isBusy;
  String? get errorMessage => _errorMessage;
  bool get requiresReauth => _requiresReauth;
  bool get isOfflineSession => _isOfflineSession;
  bool get isCloudConfigured =>
      EnvConfig.isConfigured && _authRepository != null;
  String get _cloudUnavailableMessage => EnvConfig.isConfigured
      ? 'Cloud authentication is unavailable in this application build.'
      : EnvConfig.configurationError;

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  /// Checks locally persisted session during Splash.
  /// Returns true when the user can enter the dashboard directly (offline or online).
  Future<bool> tryRestoreSessionOnLaunch() async {
    final repo = _authRepository;
    if (!EnvConfig.isConfigured || repo == null) {
      return false;
    }

    _isBusy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final snapshot = await repo.restoreOfflineOrOnlineSession();
      if (snapshot == null) {
        return false;
      }
      if (snapshot.requiresReauth) {
        _requiresReauth = true;
        _isOfflineSession = snapshot.isOfflineSession;
        _errorMessage =
            'Your session expired. Connect to the internet and sign in again.';
        return false;
      }

      _requiresReauth = false;
      _isOfflineSession = snapshot.isOfflineSession;
      await _financeController.loadFromDatabase(snapshot.userId);
      await _syncController?.bindUser(snapshot.userId);
      return true;
    } catch (e) {
      _errorMessage = ErrorMapper.map(e).message;
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<bool> signUp({
    required String fullName,
    required String email,
    required String password,
  }) async {
    final nameErr = Validators.validateName(fullName);
    final emailErr = Validators.validateEmail(email);
    final passErr = Validators.validatePassword(password, isSignUp: true);
    if (nameErr != null || emailErr != null || passErr != null) {
      _errorMessage = nameErr ?? emailErr ?? passErr;
      notifyListeners();
      return false;
    }

    final repo = _authRepository;
    if (!EnvConfig.isConfigured || repo == null) {
      _errorMessage = _cloudUnavailableMessage;
      notifyListeners();
      return false;
    }

    _isBusy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final snapshot = await repo.signUp(
        fullName: fullName.trim(),
        email: email.trim(),
        password: password,
      );
      _requiresReauth = false;
      _isOfflineSession = false;
      await _financeController.loadFromDatabase(snapshot.userId);
      await _syncController?.bindUser(snapshot.userId);
      return true;
    } catch (e) {
      final mapped = e is AppException ? e : ErrorMapper.map(e);
      _errorMessage = mapped.message;
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<bool> signIn({
    required String email,
    required String password,
  }) async {
    final emailErr = Validators.validateEmail(email);
    final passErr = Validators.validatePassword(password);
    if (emailErr != null || passErr != null) {
      _errorMessage = emailErr ?? passErr;
      notifyListeners();
      return false;
    }

    final repo = _authRepository;
    if (!EnvConfig.isConfigured || repo == null) {
      _errorMessage = _cloudUnavailableMessage;
      notifyListeners();
      return false;
    }

    _isBusy = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final snapshot = await repo.signIn(
        email: email.trim(),
        password: password,
      );
      _requiresReauth = false;
      _isOfflineSession = false;
      await _financeController.loadFromDatabase(snapshot.userId);
      await _syncController?.bindUser(snapshot.userId);
      return true;
    } catch (e) {
      final mapped = e is AppException ? e : ErrorMapper.map(e);
      _errorMessage = mapped.message;
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<bool> sendPasswordReset(String email) async {
    final emailErr = Validators.validateEmail(email);
    if (emailErr != null) {
      _errorMessage = emailErr;
      notifyListeners();
      return false;
    }
    final repo = _authRepository;
    if (!EnvConfig.isConfigured || repo == null) {
      _errorMessage = _cloudUnavailableMessage;
      notifyListeners();
      return false;
    }

    _isBusy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await repo.resetPassword(email.trim());
      return true;
    } catch (e) {
      _errorMessage = ErrorMapper.map(e).message;
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }

  Future<bool> verifyBiometricUnlock() =>
      _biometricPinService.authenticateBiometric();

  Future<void> signOut() async {
    final repo = _authRepository;
    if (EnvConfig.isConfigured && repo != null) {
      try {
        await repo.signOut();
      } catch (_) {}
      _syncController?.unbind();
      _financeController.resetForLogout();
    } else {
      _financeController.logout();
    }
  }

  Future<bool> deleteAccount() async {
    final repo = _authRepository;
    final sync = _syncController;
    if (!EnvConfig.isConfigured || repo == null || sync == null) {
      return false;
    }
    _isBusy = true;
    _errorMessage = null;
    notifyListeners();
    try {
      await sync.deleteUserAccount();
      await repo.signOut(flushPendingIfOnline: false);
      sync.unbind();
      _financeController.resetForLogout();
      return true;
    } catch (e) {
      _errorMessage = ErrorMapper.map(e).message;
      return false;
    } finally {
      _isBusy = false;
      notifyListeners();
    }
  }
}
