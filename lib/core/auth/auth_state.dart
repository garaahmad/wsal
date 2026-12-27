import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/user_model.dart';
import '../../shared/models/user_role.dart';

/// Active session state aligned with Core Agent's `UserModel` & `UserRole`.
class AuthSessionState {
  const AuthSessionState({
    required this.user,
    required this.isAuthenticated,
    this.isPreviewSession = false,
  });

  final UserModel? user;
  final bool isAuthenticated;

  /// True when previewing role workflows without a live auth backend token.
  final bool isPreviewSession;

  UserRole get role => user?.role ?? UserRole.beneficiary;
}

/// Pluggable session controller.
///
/// When integrated with Core Agent's `authControllerProvider`, override
/// [authSessionProvider] to project the real authenticated `UserModel`.
class AuthSessionNotifier extends Notifier<AuthSessionState> {
  @override
  AuthSessionState build() {
    return AuthSessionState(
      user: _previewUserForRole(UserRole.beneficiary),
      isAuthenticated: true,
      isPreviewSession: true,
    );
  }

  void setAuthenticatedUser(UserModel user, {bool isPreview = false}) {
    state = AuthSessionState(
      user: user,
      isAuthenticated: true,
      isPreviewSession: isPreview,
    );
  }

  /// Allows switching roles in development/demo builds to verify all role dashboards.
  void switchPreviewRole(UserRole role) {
    state = AuthSessionState(
      user: _previewUserForRole(role),
      isAuthenticated: true,
      isPreviewSession: true,
    );
  }

  void signOut() {
    state = const AuthSessionState(user: null, isAuthenticated: false);
  }

  static UserModel _previewUserForRole(UserRole role) {
    return switch (role) {
      UserRole.beneficiary => const UserModel(
        id: 'demo-ben-001',
        fullName: 'Layla Al-Mansour',
        email: 'layla.beneficiary@demo.accessbridge.org',
        role: UserRole.beneficiary,
        phone: '+970 59 201 4410',
        shelterName: 'Al-Amal Community Shelter (North)',
        isVerified: true,
      ),
      UserRole.organizationManager => const UserModel(
        id: 'demo-org-001',
        fullName: 'Dr. Rami Haddad',
        email: 'rami@reliefcare-demo.org',
        role: UserRole.organizationManager,
        phone: '+970 59 811 2001',
        organizationName: 'ReliefCare Medical & Aid',
        isVerified: true,
      ),
      UserRole.shelterManager => const UserModel(
        id: 'demo-shl-001',
        fullName: 'Samira Khalil',
        email: 'samira.shelter@demo.accessbridge.org',
        role: UserRole.shelterManager,
        phone: '+970 59 730 1122',
        shelterName: 'Al-Amal Community Shelter (North)',
        isVerified: true,
      ),
      UserRole.superAdmin => const UserModel(
        id: 'demo-adm-001',
        fullName: 'Tariq Al-Nasser',
        email: 'admin@demo.accessbridge.org',
        role: UserRole.superAdmin,
        isVerified: true,
      ),
      UserRole.fieldWorker => const UserModel(
        id: 'demo-fld-001',
        fullName: 'Nadia Barakat',
        email: 'nadia.field@demo.accessbridge.org',
        role: UserRole.fieldWorker,
        organizationName: 'AccessBridge Field Response Unit',
        shelterName: 'Al-Amal Community Shelter (North)',
        isVerified: true,
      ),
    };
  }
}

final authSessionProvider =
    NotifierProvider<AuthSessionNotifier, AuthSessionState>(
      AuthSessionNotifier.new,
    );

final currentUserProvider = Provider<UserModel?>((ref) {
  return ref.watch(authSessionProvider).user;
});

final currentRoleProvider = Provider<UserRole>((ref) {
  return ref.watch(authSessionProvider).role;
});
