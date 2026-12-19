import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:flutter/foundation.dart';
import 'app_exception.dart';

class ErrorMapper {
  ErrorMapper._();

  static AppException map(Object error) {
    if (error is AppException) return error;

    if (error is sb.AuthException) {
      final msg = error.message.toLowerCase();
      if (msg.contains('invalid login')) {
        return const AuthException(
          'Invalid email or password.',
          code: 'invalid_credentials',
        );
      }
      if (msg.contains('already registered') || msg.contains('exists')) {
        return const AuthException(
          'An account with this email already exists.',
          code: 'email_exists',
        );
      }
      if (msg.contains('refresh') ||
          msg.contains('expired') ||
          msg.contains('revoked') ||
          error.statusCode == '401') {
        return const AuthException(
          'Your session expired. Please sign in again to resume cloud sync.',
          code: 'session_revoked',
          requiresReauth: true,
        );
      }
      if (error.statusCode == '429') {
        return const AuthException(
          'Too many attempts. Please wait a moment and try again.',
          code: 'rate_limited',
        );
      }
      return AuthException(error.message, code: error.statusCode ?? 'auth_error');
    }

    if (error is sb.PostgrestException) {
      final msg = error.message;
      if (error.code == '42501' || msg.toLowerCase().contains('row-level security')) {
        return const AuthException(
          'You do not have permission to access that resource.',
          code: 'rls_denied',
        );
      }
      if (msg.contains('INSUFFICIENT_BALANCE')) {
        return const ValidationException(
          'Insufficient balance in source wallet.',
          code: 'insufficient_balance',
        );
      }
      if (msg.contains('LAST_WALLET_DELETE')) {
        return const ValidationException(
          'You must keep at least one active wallet.',
          code: 'last_wallet',
        );
      }
      if (error.code == '23505' || error.code == '409') {
        return const ConflictException(
          'This record conflicts with a newer server version.',
          code: 'conflict',
        );
      }
      return StorageException(
        'Cloud database operation failed (${error.code ?? 'error'}).',
        code: error.code ?? 'postgrest_error',
      );
    }

    final text = error.toString().toLowerCase();
    if (text.contains('socketexception') ||
        text.contains('failed host lookup') ||
        text.contains('timed out') ||
        text.contains('network')) {
      return const NetworkException(
        'Unable to reach InOut cloud right now. Changes remain saved offline.',
      );
    }

    debugPrint('ErrorMapper unmapped error: ${error.runtimeType}: $error');
    return const StorageException('Something went wrong. Please try again.');
  }
}
