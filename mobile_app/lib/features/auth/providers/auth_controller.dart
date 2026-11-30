import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_exception.dart';
import '../../../core/providers.dart';
import '../../../models/user.dart';
import '../data/auth_repository.dart';

/// Where the app is in the sign-in lifecycle. The router uses this to decide
/// which screens are reachable.
sealed class AuthState {
  const AuthState();
}

/// App just started; checking for a saved session.
final class AuthChecking extends AuthState {
  const AuthChecking();
}

final class AuthSignedOut extends AuthState {
  const AuthSignedOut({this.message});

  /// Optional info for the login screen, e.g. "Your session expired".
  final String? message;
}

final class AuthSignedIn extends AuthState {
  const AuthSignedIn(this.user);
  final AppUser user;
}

/// A saved session exists but the server couldn't be reached at startup.
final class AuthStartupError extends AuthState {
  const AuthStartupError(this.message);
  final String message;
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);

/// Convenience: the signed-in user, or null.
AppUser? watchCurrentUser(WidgetRef ref) {
  final state = ref.watch(authControllerProvider);
  return state is AuthSignedIn ? state.user : null;
}

class AuthController extends Notifier<AuthState> {
  AuthRepository get _repo => ref.read(authRepositoryProvider);

  @override
  AuthState build() {
    Future.microtask(restore);
    return const AuthChecking();
  }

  Future<void> restore() async {
    state = const AuthChecking();
    try {
      final user = await _repo.restoreSession();
      state = user == null ? const AuthSignedOut() : AuthSignedIn(user);
    } on ApiException catch (e) {
      state = AuthStartupError(e.message);
    } catch (_) {
      state = const AuthStartupError(
          'Something went wrong while starting up. Please try again.');
    }
  }

  /// Throws [ApiException] so the login screen can show the reason.
  Future<void> login(String email, String password) async {
    final user = await _repo.login(email, password);
    state = AuthSignedIn(user);
  }

  Future<void> logout() async {
    await _repo.logout();
    state = const AuthSignedOut();
  }

  /// Used from the startup error screen: forget the saved session.
  Future<void> discardSession() async {
    await ref.read(tokenStorageProvider).clear();
    state = const AuthSignedOut();
  }

  /// Called by the API client when the server rejects the refresh token.
  void onSessionExpired() {
    if (state is AuthSignedIn || state is AuthChecking) {
      state = const AuthSignedOut(
          message: 'Your session expired. Please sign in again.');
    }
  }

  /// Throws [ApiException] on failure.
  Future<void> changePassword(String current, String next) async {
    await _repo.changePassword(current, next);
    final s = state;
    if (s is AuthSignedIn) {
      state = AuthSignedIn(s.user.copyWith(mustChangePassword: false));
    }
  }
}
