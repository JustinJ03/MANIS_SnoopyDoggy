import 'package:supabase_flutter/supabase_flutter.dart';

import 'repositories.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._auth);
  final GoTrueClient _auth;

  @override
  bool get isSignedIn => _auth.currentSession != null;

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await _auth.signInWithPassword(email: email, password: password);
    } on AuthRetryableFetchException {
      throw const AuthFailure(AuthFailureKind.connection);
    } on AuthException {
      throw const AuthFailure(AuthFailureKind.invalidCredentials);
    } catch (_) {
      // Socket/HTTP errors before Supabase answers.
      throw const AuthFailure(AuthFailureKind.connection);
    }
  }

  @override
  Future<bool> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final res = await _auth.signUp(
        email: email,
        password: password,
        data: {'name': name},
      );
      return res.session != null;
    } on AuthRetryableFetchException {
      throw const AuthFailure(AuthFailureKind.connection);
    } on AuthWeakPasswordException {
      throw const AuthFailure(AuthFailureKind.weakPassword);
    } on AuthException catch (e) {
      final msg = e.message.toLowerCase();
      if (e.code == 'user_already_exists' ||
          e.code == 'email_exists' ||
          msg.contains('already')) {
        throw const AuthFailure(AuthFailureKind.emailTaken);
      }
      throw const AuthFailure(AuthFailureKind.invalidCredentials);
    } catch (_) {
      throw const AuthFailure(AuthFailureKind.connection);
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
