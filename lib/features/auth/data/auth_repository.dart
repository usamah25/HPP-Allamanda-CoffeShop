import 'package:allamanda_hpp/core/errors/app_failure.dart';
import 'package:allamanda_hpp/features/auth/domain/auth_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;

/// Abstraction hiding Supabase Auth details from domain and presentation layers.
abstract interface class AuthRepository {
  AuthUser? get currentUser;

  Stream<AuthUser?> authStateChanges();

  Future<AuthUser> signInWithPassword({
    required String email,
    required String password,
  });

  Future<void> signOut();
}

class SupabaseAuthRepository implements AuthRepository {
  const SupabaseAuthRepository(this._auth);

  final sb.GoTrueClient _auth;

  @override
  AuthUser? get currentUser {
    final user = _auth.currentUser;
    return user == null ? null : _mapUser(user);
  }

  @override
  Stream<AuthUser?> authStateChanges() {
    return _auth.onAuthStateChange.map((event) {
      final user = event.session?.user;
      return user == null ? null : _mapUser(user);
    });
  }

  @override
  Future<AuthUser> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim();
    if (normalizedEmail.isEmpty) {
      throw const ValidationFailure(
        message: 'Email wajib diisi.',
        actionHint: 'Masukkan alamat email akun Anda.',
      );
    }
    if (password.isEmpty) {
      throw const ValidationFailure(
        message: 'Kata sandi wajib diisi.',
        actionHint: 'Masukkan kata sandi akun Anda.',
      );
    }

    try {
      final response = await _auth.signInWithPassword(
        email: normalizedEmail,
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure(
          message: 'Gagal memulai sesi login.',
          actionHint: 'Silakan coba masuk kembali.',
        );
      }
      return _mapUser(user);
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (error) {
      throw AppErrorMapper.map(error);
    }
  }

  AuthUser _mapUser(sb.User user) {
    return AuthUser(
      id: user.id,
      email: user.email ?? '',
    );
  }
}
