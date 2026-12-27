/// Base typed exception hierarchy used across networking, security, and features.
sealed class AppException implements Exception {
  const AppException({
    required this.message,
    this.code,
    this.statusCode,
    this.cause,
  });

  final String message;
  final String? code;
  final int? statusCode;
  final Object? cause;

  @override
  String toString() =>
      '$runtimeType(code: $code, statusCode: $statusCode, message: $message)';
}

/// Connectivity, DNS, SSL, or timeout failures.
final class NetworkException extends AppException {
  const NetworkException({
    required super.message,
    this.isTimeout = false,
    super.code = 'network_error',
    super.cause,
  });

  final bool isTimeout;
}

/// HTTP 401 — Invalid credentials or expired/revoked session.
final class UnauthorizedException extends AppException {
  const UnauthorizedException({
    required super.message,
    this.isSessionExpired = false,
    super.code = 'unauthorized',
    super.statusCode = 401,
    super.cause,
  });

  final bool isSessionExpired;
}

/// HTTP 403 — Backend authorization/RBAC denial.
final class ForbiddenException extends AppException {
  const ForbiddenException({
    required super.message,
    super.code = 'forbidden',
    super.statusCode = 403,
    super.cause,
  });
}

/// HTTP 400 / 422 — Input or business-rule validation failure.
final class ValidationException extends AppException {
  const ValidationException({
    required super.message,
    this.fieldErrors = const {},
    super.code = 'validation_error',
    super.statusCode = 422,
    super.cause,
  });

  final Map<String, List<String>> fieldErrors;
}

/// HTTP 404 — Requested resource not found.
final class NotFoundException extends AppException {
  const NotFoundException({
    required super.message,
    super.code = 'not_found',
    super.statusCode = 404,
    super.cause,
  });
}

/// HTTP 409 — Duplicate or conflicting state (e.g. email already registered).
final class ConflictException extends AppException {
  const ConflictException({
    required super.message,
    super.code = 'conflict',
    super.statusCode = 409,
    super.cause,
  });
}

/// HTTP 429 — Too many requests.
final class RateLimitException extends AppException {
  const RateLimitException({
    required super.message,
    super.code = 'rate_limited',
    super.statusCode = 429,
    super.cause,
  });
}

/// HTTP 5xx — Unexpected backend/server failure.
final class ServerException extends AppException {
  const ServerException({
    required super.message,
    super.code = 'server_error',
    super.statusCode = 500,
    super.cause,
  });
}

/// Local secure storage or serialization error.
final class StorageException extends AppException {
  const StorageException({
    required super.message,
    super.code = 'storage_error',
    super.cause,
  });
}

/// Missing or invalid runtime configuration (e.g. missing API_BASE_URL).
final class ConfigurationException extends AppException {
  const ConfigurationException({
    required super.message,
    super.code = 'configuration_error',
    super.cause,
  });
}

/// Catch-all for unexpected failures.
final class UnknownException extends AppException {
  const UnknownException({
    required super.message,
    super.code = 'unknown_error',
    super.statusCode,
    super.cause,
  });
}
