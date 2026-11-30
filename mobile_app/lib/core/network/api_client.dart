import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../storage/token_storage.dart';
import 'api_exception.dart';

enum _RefreshResult { refreshed, rejected, unreachable }

/// HTTP client for the FastAPI backend.
///
/// - Adds `Authorization: Bearer <access token>` to every request
///   (except ones sent with `auth: false`, like login).
/// - When the server answers 401, it uses the refresh token once to get a new
///   access token and repeats the request. If the server rejects the refresh
///   token, the user is signed out via [onSessionExpired].
/// - Converts every failure into an [ApiException].
class ApiClient {
  ApiClient({
    required TokenStorage tokenStorage,
    required void Function() onSessionExpired,
    String? baseUrl,
  })  : _tokens = tokenStorage,
        _onSessionExpired = onSessionExpired {
    final options = BaseOptions(
      baseUrl: '${baseUrl ?? AppConfig.apiBaseUrl}/api',
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      contentType: Headers.jsonContentType,
      responseType: ResponseType.json,
    );
    _dio = Dio(options);
    // A second client without interceptors, used for refresh + retry so the
    // interceptor never calls itself.
    _plain = Dio(options);
    _dio.interceptors.add(
      QueuedInterceptorsWrapper(onRequest: _onRequest, onError: _onError),
    );
  }

  final TokenStorage _tokens;
  final void Function() _onSessionExpired;
  late final Dio _dio;
  late final Dio _plain;

  static const _skipAuth = 'skip_auth';
  static const _retried = 'retried';

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _dio.get<dynamic>(path, queryParameters: query));

  Future<dynamic> post(String path, {Object? data, bool auth = true}) =>
      _send(() => _dio.post<dynamic>(
            path,
            data: data,
            options: Options(extra: {_skipAuth: !auth}),
          ));

  Future<dynamic> put(String path, {Object? data}) =>
      _send(() => _dio.put<dynamic>(path, data: data));

  Future<dynamic> patch(String path, {Object? data}) =>
      _send(() => _dio.patch<dynamic>(path, data: data));

  Future<dynamic> delete(String path) =>
      _send(() => _dio.delete<dynamic>(path));

  Future<dynamic> _send(Future<Response<dynamic>> Function() call) async {
    try {
      final response = await call();
      return response.data;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[_skipAuth] != true) {
      final token = await _tokens.readAccessToken();
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  Future<void> _onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final canRefresh = err.response?.statusCode == 401 &&
        options.extra[_skipAuth] != true &&
        options.extra[_retried] != true;
    if (!canRefresh) {
      handler.next(err);
      return;
    }

    // If another queued request already refreshed the token, just retry.
    final usedHeader = options.headers['Authorization'];
    final current = await _tokens.readAccessToken();
    final alreadyRefreshed =
        current != null && usedHeader != 'Bearer $current';

    if (!alreadyRefreshed) {
      final result = await _refreshTokens();
      if (result == _RefreshResult.rejected) {
        _onSessionExpired();
        handler.next(err);
        return;
      }
      if (result == _RefreshResult.unreachable) {
        handler.next(err);
        return;
      }
    }

    try {
      final token = await _tokens.readAccessToken();
      options.headers['Authorization'] = 'Bearer $token';
      options.extra[_retried] = true;
      final response = await _plain.fetch<dynamic>(options);
      handler.resolve(response);
    } on DioException catch (e) {
      handler.next(e);
    }
  }

  Future<_RefreshResult> _refreshTokens() async {
    final refresh = await _tokens.readRefreshToken();
    if (refresh == null) return _RefreshResult.rejected;
    try {
      final res = await _plain.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refresh_token': refresh},
      );
      final data = res.data!;
      await _tokens.save(
        accessToken: data['access_token'] as String,
        refreshToken: data['refresh_token'] as String,
      );
      return _RefreshResult.refreshed;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 400 || status == 401 || status == 403) {
        await _tokens.clear();
        return _RefreshResult.rejected;
      }
      // Network problem or server error: keep the tokens, try again later.
      return _RefreshResult.unreachable;
    }
  }
}
