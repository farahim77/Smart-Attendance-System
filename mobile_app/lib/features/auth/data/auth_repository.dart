import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/storage/token_storage.dart';
import '../../../models/user.dart';

/// Everything the app needs from the authentication API.
/// Implemented by [ApiAuthRepository] (real server) and, in demo mode only,
/// by `MockAuthRepository`.
abstract interface class AuthRepository {
  /// Returns the signed-in user if a stored session is still valid,
  /// `null` if there is none. Throws [ApiException] if the server can't be
  /// reached (so the app can offer "Try again" instead of logging out).
  Future<AppUser?> restoreSession();

  /// Throws [ApiException] (e.g. code `invalid_credentials`) on failure.
  Future<AppUser> login(String email, String password);

  Future<void> logout();

  /// Returns the server's message. Throws [ApiException] with code
  /// `email_not_configured` when the college hasn't set up email delivery.
  Future<String> requestPasswordReset(String email);

  Future<void> changePassword(String currentPassword, String newPassword);
}

class ApiAuthRepository implements AuthRepository {
  ApiAuthRepository(this._api, this._tokens);

  final ApiClient _api;
  final TokenStorage _tokens;

  @override
  Future<AppUser?> restoreSession() async {
    if (!await _tokens.hasSession()) return null;
    try {
      final data = await _api.get('/auth/me');
      return AppUser.fromJson(data as Map<String, dynamic>);
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await _tokens.clear();
        return null;
      }
      rethrow;
    }
  }

  @override
  Future<AppUser> login(String email, String password) async {
    final data = await _api.post(
      '/auth/login',
      data: {'email': email.trim(), 'password': password},
      auth: false,
    ) as Map<String, dynamic>;
    await _tokens.save(
      accessToken: data['access_token'] as String,
      refreshToken: data['refresh_token'] as String,
    );
    return AppUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  @override
  Future<void> logout() async {
    final refresh = await _tokens.readRefreshToken();
    try {
      if (refresh != null) {
        await _api.post('/auth/logout', data: {'refresh_token': refresh});
      }
    } on ApiException {
      // Server unreachable: the local sign-out below still happens, and the
      // refresh token expires on its own on the server.
    } finally {
      await _tokens.clear();
    }
  }

  @override
  Future<String> requestPasswordReset(String email) async {
    final data = await _api.post(
      '/auth/forgot-password',
      data: {'email': email.trim()},
      auth: false,
    );
    final message = data is Map ? data['message'] as String? : null;
    return message ??
        'If that email belongs to an account, a reset link has been sent.';
  }

  /// The server signs out every other device and returns fresh tokens for
  /// this one, so they must be saved or the next request would fail.
  @override
  Future<void> changePassword(String currentPassword, String newPassword) async {
    final data = await _api.post('/auth/change-password', data: {
      'current_password': currentPassword,
      'new_password': newPassword,
    }) as Map<String, dynamic>;
    await _tokens.save(
      accessToken: data['access_token'] as String,
      refreshToken: data['refresh_token'] as String,
    );
  }
}
