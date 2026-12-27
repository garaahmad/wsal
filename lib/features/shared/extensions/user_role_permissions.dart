import '../../../shared/models/user_role.dart';

/// Feature-level capability checks built on top of Core's [UserRole].
///
/// NOTE: Backend APIs MUST independently enforce every authorization rule.
extension UserRolePermissionsX on UserRole {
  /// Only authorized oversight (`superAdmin`) may view the anonymized
  /// confidential complaint review queue.
  bool get canReviewConfidentialComplaints => this == UserRole.superAdmin;

  /// Staff roles authorized to scan and verify beneficiary QR tokens.
  bool get canScanBeneficiaryQr =>
      this == UserRole.organizationManager ||
      this == UserRole.shelterManager ||
      this == UserRole.fieldWorker ||
      this == UserRole.superAdmin;
}
