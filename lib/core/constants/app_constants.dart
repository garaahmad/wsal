/// Application-wide constants for AccessBridge (aligned with Core Agent).
abstract final class AppConstants {
  static const String appName = 'AccessBridge';
  static const String appVersion = '1.0.0';

  // Validation constraints
  static const int minPasswordLength = 8;
  static const int maxPasswordLength = 128;
  static const int minNameLength = 2;

  // Secure storage keys
  static const String accessTokenKey = 'accessbridge.auth.access_token';
  static const String refreshTokenKey = 'accessbridge.auth.refresh_token';
  static const String tokenTypeKey = 'accessbridge.auth.token_type';
  static const String tokenExpiryKey = 'accessbridge.auth.token_expiry';
  static const String cachedUserKey = 'accessbridge.auth.cached_user';

  // SharedPreferences keys (non-sensitive preferences only)
  static const String onboardingCompletedKey =
      'accessbridge.prefs.onboarding_completed';
  static const String localeCodeKey = 'accessbridge.prefs.locale_code';
  static const String themeModeKey = 'accessbridge.prefs.theme_mode';
}
