/// Centralized API route paths relative to `AppConfig.apiBaseUrl`.
abstract final class ApiEndpoints {
  // Authentication
  static const String login = '/auth/login';
  static const String register = '/auth/register';
  static const String logout = '/auth/logout';
  static const String refreshToken = '/auth/refresh';
  static const String currentUser = '/auth/me';

  // Account & Platform
  static const String profile = '/profile';
  static const String notifications = '/notifications';
  static const String dashboardSummary = '/dashboard/summary';
}
