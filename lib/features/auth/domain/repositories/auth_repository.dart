import '../../data/models/auth_requests.dart';
import '../../data/models/auth_session.dart';
import '../../data/models/auth_tokens.dart';

/// Domain contract for authentication and session lifecycle operations.
abstract interface class AuthRepository {
  Future<AuthSession> login(LoginRequest request);
  Future<AuthSession> register(RegisterRequest request);
  Future<void> logout();
  Future<AuthSession?> restoreSession();
  Future<AuthTokens?> refreshSession();
}
