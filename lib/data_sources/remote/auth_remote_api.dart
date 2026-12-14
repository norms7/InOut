import 'package:supabase_flutter/supabase_flutter.dart';

import 'supabase_client_provider.dart';

class AuthRemoteApi {
  SupabaseClient get _client => SupabaseClientProvider.client;

  Session? get currentSession =>
      SupabaseClientProvider.isInitialized ? _client.auth.currentSession : null;

  User? get currentUser =>
      SupabaseClientProvider.isInitialized ? _client.auth.currentUser : null;

  Future<AuthResponse> signUp({
    required String fullName,
    required String email,
    required String password,
  }) {
    return _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim()},
    );
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> resetPassword(String email) {
    return _client.auth.resetPasswordForEmail(email.trim());
  }

  Future<AuthResponse> refreshSession() {
    return _client.auth.refreshSession();
  }

  Future<void> signOut() {
    return _client.auth.signOut();
  }
}
