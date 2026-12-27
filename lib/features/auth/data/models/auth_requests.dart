import '../../../../shared/models/user_role.dart';

/// Payload for `POST /auth/login`.
class LoginRequest {
  const LoginRequest({
    required this.email,
    required this.password,
  });

  final String email;
  final String password;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'email': email.trim().toLowerCase(),
      'password': password,
    };
  }
}

/// Payload for `POST /auth/register`.
///
/// SECURITY NOTE:
/// `requestedRole` is a user-supplied onboarding intent only (and excludes
/// privileged roles like `super_admin`). The backend is solely responsible for
/// validating, verifying, and assigning the authoritative user role.
class RegisterRequest {
  const RegisterRequest({
    required this.fullName,
    required this.email,
    required this.password,
    required this.requestedRole,
    this.phone,
  });

  final String fullName;
  final String email;
  final String password;
  final UserRole requestedRole;
  final String? phone;

  Map<String, dynamic> toJson() {
    final safeRole = requestedRole.isSelfRegistrable
        ? requestedRole
        : UserRole.beneficiary;
    return <String, dynamic>{
      'full_name': fullName.trim(),
      'email': email.trim().toLowerCase(),
      'password': password,
      'requested_role': safeRole.wireValue,
      if (phone != null && phone!.trim().isNotEmpty) 'phone': phone!.trim(),
    };
  }
}

/// Payload for `POST /auth/refresh`.
class RefreshTokenRequest {
  const RefreshTokenRequest({required this.refreshToken});

  final String refreshToken;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'refresh_token': refreshToken,
    };
  }
}
