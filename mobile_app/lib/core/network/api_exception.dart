import 'package:dio/dio.dart';

/// The single error type screens deal with. Its [message] is always safe to
/// show to the user.
///
/// The backend returns errors as `{"error": {"code": "...", "message": "..."}}`.
class ApiException implements Exception {
  const ApiException(this.code, this.message, {this.statusCode});

  final String code;
  final String message;
  final int? statusCode;

  bool get isNetworkError => code == 'network_error';
  bool get isUnauthorized => statusCode == 401;

  factory ApiException.fromDio(DioException e) {
    final response = e.response;
    final data = response?.data;
    if (data is Map && data['error'] is Map) {
      final err = data['error'] as Map;
      return ApiException(
        err['code']?.toString() ?? 'error',
        err['message']?.toString() ?? 'Something went wrong. Please try again.',
        statusCode: response?.statusCode,
      );
    }

    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.connectionError:
      case DioExceptionType.sendTimeout:
        return const ApiException(
          'network_error',
          "Can't reach the server. Check your connection and try again.",
        );
      case DioExceptionType.receiveTimeout:
        return const ApiException(
          'timeout',
          'The server took too long to respond. Please try again.',
        );
      default:
        break;
    }

    final status = response?.statusCode;
    if (status == 401) {
      return const ApiException(
        'unauthorized',
        'Your session has expired. Please sign in again.',
        statusCode: 401,
      );
    }
    if (status == 403) {
      return const ApiException(
        'forbidden',
        "You don't have permission to do that.",
        statusCode: 403,
      );
    }
    if (status != null && status >= 500) {
      return ApiException(
        'server_error',
        'The server had a problem. Please try again shortly.',
        statusCode: status,
      );
    }
    return ApiException(
      'unknown_error',
      'Something went wrong. Please try again.',
      statusCode: status,
    );
  }

  @override
  String toString() => message;
}
