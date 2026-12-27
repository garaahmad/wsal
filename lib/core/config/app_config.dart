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

/// Centralized, environment-driven application configuration aligned with Core Agent.
class AppConfig {
  const AppConfig({
    required this.environment,
    required this.apiBaseUrl,
    this.connectTimeout = const Duration(seconds: 15),
    this.receiveTimeout = const Duration(seconds: 20),
    this.sendTimeout = const Duration(seconds: 20),
    this.supportsTokenRefresh = true,
    this.enableNetworkLogging = false,
    this.allowDemoFallback = true,
  });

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
      defaultValue: 15,
    );
    const demoFallback = bool.fromEnvironment(
      'ALLOW_DEMO_FALLBACK',
      defaultValue: true,
    );

    final environment = AppEnvironment.parse(rawEnv);
    final sanitizedBaseUrl = _normalizeBaseUrl(rawBaseUrl);
    final effectiveBaseUrl = sanitizedBaseUrl.isNotEmpty
        ? sanitizedBaseUrl
        : (environment == AppEnvironment.development
              ? localDevFallbackBaseUrl
              : '');

    final timeout = Duration(seconds: timeoutSeconds > 0 ? timeoutSeconds : 15);

    return AppConfig(
      environment: environment,
      apiBaseUrl: effectiveBaseUrl,
      connectTimeout: timeout,
      receiveTimeout: timeout,
      sendTimeout: timeout,
      supportsTokenRefresh: supportsRefresh,
      enableNetworkLogging: environment != AppEnvironment.production,
      allowDemoFallback: environment != AppEnvironment.production && demoFallback,
    );
  }

  final AppEnvironment environment;
  final String apiBaseUrl;
  final Duration connectTimeout;
  final Duration receiveTimeout;
  final Duration sendTimeout;
  final bool supportsTokenRefresh;
  final bool enableNetworkLogging;
  final bool allowDemoFallback;

  bool get isConfigured {
    final uri = Uri.tryParse(apiBaseUrl);
    return apiBaseUrl.isNotEmpty &&
        uri != null &&
        uri.hasScheme &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  bool get isProduction => environment == AppEnvironment.production;

  static String _normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }
}
