sealed class AppException implements Exception {
  final String message;
  final String code;

  const AppException(this.message, {this.code = 'unknown'});

  @override
  String toString() => '$runtimeType($code): $message';
}

class NetworkException extends AppException {
  const NetworkException(super.message, {super.code = 'network_error'});
}

class OnlineRequiredException extends AppException {
  const OnlineRequiredException([
    super.message =
        'Internet connection is required for first-time account registration and cloud setup.',
  ]) : super(code: 'online_required');
}

class AuthException extends AppException {
  final bool requiresReauth;

  const AuthException(
    super.message, {
    super.code = 'auth_error',
    this.requiresReauth = false,
  });
}

class ValidationException extends AppException {
  const ValidationException(super.message, {super.code = 'validation_error'});
}

class ConflictException extends AppException {
  const ConflictException(super.message, {super.code = 'conflict'});
}

class StorageException extends AppException {
  const StorageException(super.message, {super.code = 'storage_error'});
}
