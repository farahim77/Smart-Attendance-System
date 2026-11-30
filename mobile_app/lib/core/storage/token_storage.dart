import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Keeps the JWT access token and refresh token in Android Keystore-backed
/// secure storage. Tokens are never written to SharedPreferences or logs.
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  String? _accessCache;

  static const _accessKey = 'sa_access_token';
  static const _refreshKey = 'sa_refresh_token';

  Future<String?> readAccessToken() async =>
      _accessCache ??= await _storage.read(key: _accessKey);

  Future<String?> readRefreshToken() => _storage.read(key: _refreshKey);

  Future<bool> hasSession() async => (await readRefreshToken()) != null;

  Future<void> save({
    required String accessToken,
    required String refreshToken,
  }) async {
    _accessCache = accessToken;
    await _storage.write(key: _accessKey, value: accessToken);
    await _storage.write(key: _refreshKey, value: refreshToken);
  }

  Future<void> clear() async {
    _accessCache = null;
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
  }
}
