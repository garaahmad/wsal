import '../../../../shared/models/user_model.dart';
import 'auth_tokens.dart';

/// Represents a complete authenticated session returned by the backend.
class AuthSession {
  const AuthSession({
    required this.user,
    required this.tokens,
  });

  final UserModel user;
  final AuthTokens tokens;

  factory AuthSession.fromJson(Map<String, dynamic> json) {
    final payload = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    final userJson = payload['user'];
    if (userJson is! Map<String, dynamic>) {
      throw const FormatException('Auth session JSON missing user object.');
    }

    return AuthSession(
      user: UserModel.fromJson(userJson),
      tokens: AuthTokens.fromJson(payload),
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'user': user.toJson(),
      'tokens': tokens.toJson(),
    };
  }

  AuthSession copyWith({
    UserModel? user,
    AuthTokens? tokens,
  }) {
    return AuthSession(
      user: user ?? this.user,
      tokens: tokens ?? this.tokens,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is AuthSession &&
            runtimeType == other.runtimeType &&
            user == other.user &&
            tokens == other.tokens;
  }

  @override
  int get hashCode => Object.hash(user, tokens);
}
