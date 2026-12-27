import 'package:dio/dio.dart';

import 'app_exception.dart';

/// Translates low-level [DioException] and runtime errors into typed [AppException].
abstract final class ErrorMapper {
  static AppException fromObject(Object error) {
    if (error is AppException) return error;
    if (error is DioException) return fromDioException(error);
    if (error is StateError) {
      return ConfigurationException(message: error.message, cause: error);
    }
    return UnknownException(
      message: 'An unexpected error occurred. Please try again.',
      cause: error,
    );
  }

  static AppException fromDioException(DioException error) {
    if (error.error is AppException) {
      return error.error! as AppException;
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return NetworkException(
          message: 'The request timed out. Please check your connection.',
          isTimeout: true,
          cause: error,
        );
      case DioExceptionType.connectionError:
        return NetworkException(
          message:
              'Unable to reach the server. Please check your internet connection.',
          cause: error,
        );
      case DioExceptionType.badCertificate:
        return NetworkException(
          message: 'A secure connection could not be verified.',
          code: 'bad_certificate',
          cause: error,
        );
      case DioExceptionType.cancel:
        return NetworkException(
          message: 'The request was cancelled.',
          code: 'request_cancelled',
          cause: error,
        );
      case DioExceptionType.badResponse:
        return _fromResponse(error.response, error);
      case DioExceptionType.unknown:
        return NetworkException(
          message: 'A network error occurred. Please try again.',
          cause: error,
        );
    }
  }

  static AppException _fromResponse(
    Response<dynamic>? response,
    DioException cause,
  ) {
    final statusCode = response?.statusCode ?? 0;
    final body = response?.data;
    final extractedMessage = _extractMessage(body);
    final extractedCode = _extractCode(body);
    final fieldErrors = _extractFieldErrors(body);

    switch (statusCode) {
      case 400:
      case 422:
        return ValidationException(
          message:
              extractedMessage ??
              'Please review the submitted information and try again.',
          fieldErrors: fieldErrors,
          code: extractedCode ?? 'validation_error',
          statusCode: statusCode,
          cause: cause,
        );
      case 401:
        return UnauthorizedException(
          message:
              extractedMessage ??
              'Authentication required. Please sign in again.',
          code: extractedCode ?? 'unauthorized',
          statusCode: 401,
          cause: cause,
        );
      case 403:
        return ForbiddenException(
          message:
              extractedMessage ??
              'You do not have permission to perform this action.',
          code: extractedCode ?? 'forbidden',
          statusCode: 403,
          cause: cause,
        );
      case 404:
        return NotFoundException(
          message: extractedMessage ?? 'The requested resource was not found.',
          code: extractedCode ?? 'not_found',
          statusCode: 404,
          cause: cause,
        );
      case 409:
        return ConflictException(
          message:
              extractedMessage ?? 'This record conflicts with existing data.',
          code: extractedCode ?? 'conflict',
          statusCode: 409,
          cause: cause,
        );
      case 429:
        return RateLimitException(
          message:
              extractedMessage ??
              'Too many requests. Please wait a moment and try again.',
          code: extractedCode ?? 'rate_limited',
          statusCode: 429,
          cause: cause,
        );
      default:
        if (statusCode >= 500) {
          return ServerException(
            message:
                extractedMessage ??
                'The server encountered an error. Please try again later.',
            code: extractedCode ?? 'server_error',
            statusCode: statusCode,
            cause: cause,
          );
        }
        return UnknownException(
          message:
              extractedMessage ?? 'Request failed with status $statusCode.',
          code: extractedCode ?? 'http_$statusCode',
          statusCode: statusCode,
          cause: cause,
        );
    }
  }

  static String? _extractMessage(dynamic data) {
    if (data is Map) {
      for (final key in const ['message', 'detail', 'error', 'title']) {
        final value = data[key];
        if (value is String && value.trim().isNotEmpty) {
          return value.trim();
        }
      }
      final nestedError = data['error'];
      if (nestedError is Map && nestedError['message'] is String) {
        final msg = (nestedError['message'] as String).trim();
        if (msg.isNotEmpty) return msg;
      }
    }
    return null;
  }

  static String? _extractCode(dynamic data) {
    if (data is Map) {
      final code = data['code'] ?? data['error_code'];
      if (code is String && code.trim().isNotEmpty) {
        return code.trim();
      }
    }
    return null;
  }

  static Map<String, List<String>> _extractFieldErrors(dynamic data) {
    if (data is! Map) return const {};
    final errors = data['errors'];
    if (errors is! Map) return const {};

    final result = <String, List<String>>{};
    for (final entry in errors.entries) {
      final key = entry.key.toString();
      final value = entry.value;
      if (value is List) {
        final messages = value
            .map((item) => item.toString().trim())
            .where((item) => item.isNotEmpty)
            .toList(growable: false);
        if (messages.isNotEmpty) result[key] = messages;
      } else if (value is String && value.trim().isNotEmpty) {
        result[key] = [value.trim()];
      }
    }
    return result;
  }
}
