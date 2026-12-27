/// Supported runtime environments for AccessBridge.
enum AppEnvironment {
  development,
  staging,
  production;

  static AppEnvironment parse(String raw) {
    return switch (raw.trim().toLowerCase()) {
      'prod' || 'production' => AppEnvironment.production,
      'stage' || 'staging' => AppEnvironment.staging,
      _ => AppEnvironment.development,
    };
  }
}

/// Centralized, environment-driven application configuration.
///
/// Configure via Dart compile-time defines:
/// ```bash
/// flutter run \
///   --dart-define=APP_ENV=staging \
///   --dart-define=API_BASE_URL=https://api.staging.example.org/api/v1
/// ```
///
/// Production URLs are never hardcoded in source control.
class AppConfig {
  const AppConfig({
    required this.environment,
    required this.apiBaseUrl,
    this.connectTimeout = const Duration(seconds: 15),
    this.receiveTimeout = const Duration(seconds: 20),
    this.sendTimeout = const Duration(seconds: 20),
    this.supportsTokenRefresh = true,
    this.enableNetworkLogging = false,
  });

  /// Standard Android emulator loopback URL used ONLY for local development
  /// when `API_BASE_URL` is omitted.
  static const String localDevFallbackBaseUrl = 'http://10.0.2.2:8000/api/v1';

  factory AppConfig.fromEnvironment() {
    const rawEnv = String.fromEnvironment(
      'APP_ENV',
      defaultValue: 'development',
    );
    const rawBaseUrl = String.fromEnvironment('API_BASE_URL');
    const supportsRefresh = bool.fromEnvironment(
      'SUPPORTS_TOKEN_REFRESH',
      defaultValue: true,
    );
    const timeoutSeconds = int.fromEnvironment(
      'API_TIMEOUT_SECONDS',
      defaultValue: 20,
    );

    final environment = AppEnvironment.parse(rawEnv);
    final sanitizedBaseUrl = _normalizeBaseUrl(rawBaseUrl);

    final effectiveBaseUrl = sanitizedBaseUrl.isNotEmpty
        ? sanitizedBaseUrl
        : (environment == AppEnvironment.development
            ? localDevFallbackBaseUrl
            : '');

    final timeout = Duration(
      seconds: timeoutSeconds > 0 ? timeoutSeconds : 20,
    );

    return AppConfig(
      environment: environment,
      apiBaseUrl: effectiveBaseUrl,
      connectTimeout: timeout,
      receiveTimeout: timeout,
      sendTimeout: timeout,
      supportsTokenRefresh: supportsRefresh,
      enableNetworkLogging: environment != AppEnvironment.production,
    );
  }

  final AppEnvironment environment;
  final String apiBaseUrl;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final Duration sendTimeout;
  final bool supportsTokenRefresh;
  final bool enableNetworkLogging;

  bool get isConfigured {
    final uri = Uri.tryParse(apiBaseUrl);
    return apiBaseUrl.isNotEmpty &&
        uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  bool get isProduction => environment == AppEnvironment.production;

  /// Validates that required configuration is present before making network calls.
  void validate() {
    if (!isConfigured) {
      throw StateError(
        'API_BASE_URL is not configured for ${environment.name}. '
        'Pass --dart-define=API_BASE_URL=<your-api-base-url>.',
      );
    }
    if (isProduction && !apiBaseUrl.startsWith('https://')) {
      throw StateError(
        'Production API_BASE_URL must use HTTPS.',
      );
    }
  }

  static String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }
}
