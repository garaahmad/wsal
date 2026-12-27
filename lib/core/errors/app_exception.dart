/// Base typed exception hierarchy aligned with Core Agent (`feature/flutter`).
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

final class NetworkException extends AppException {
  const NetworkException({
    required super.message,
    this.isTimeout = false,
    super.code = 'network_error',
    super.cause,
  });

  final bool isTimeout;
}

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

final class ForbiddenException extends AppException {
  const ForbiddenException({
    required super.message,
    super.code = 'forbidden',
    super.statusCode = 403,
    super.cause,
  });
}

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

final class NotFoundException extends AppException {
  const NotFoundException({
    required super.message,
    super.code = 'not_found',
    super.statusCode = 404,
    super.cause,
  });
}

final class ConflictException extends AppException {
  const ConflictException({
    required super.message,
    super.code = 'conflict',
    super.statusCode = 409,
    super.cause,
  });
}

final class RateLimitException extends AppException {
  const RateLimitException({
    required super.message,
    super.code = 'rate_limited',
    super.statusCode = 429,
    super.cause,
  });
}

final class ServerException extends AppException {
  const ServerException({
    required super.message,
    super.code = 'server_error',
    super.statusCode = 500,
    super.cause,
  });
}

final class StorageException extends AppException {
  const StorageException({
    required super.message,
    super.code = 'storage_error',
    super.cause,
  });
}

final class ConfigurationException extends AppException {
  const ConfigurationException({
    required super.message,
    super.code = 'configuration_error',
    super.cause,
  });
}

final class UnknownException extends AppException {
  const UnknownException({
    required super.message,
    super.code = 'unknown_error',
    super.statusCode,
    super.cause,
  });
}
