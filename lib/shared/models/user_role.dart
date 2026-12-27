/// Roles supported by AccessBridge (aligned with Core Agent contract).
enum UserRole {
  superAdmin(
    wireValue: 'super_admin',
    routeSegment: 'super-admin',
    isSelfRegistrable: false,
  ),
  shelterManager(
    wireValue: 'shelter_manager',
    routeSegment: 'shelter-manager',
    isSelfRegistrable: true,
  ),
  organizationManager(
    wireValue: 'organization_manager',
    routeSegment: 'organization-manager',
    isSelfRegistrable: true,
  ),
  fieldWorker(
    wireValue: 'field_worker',
    routeSegment: 'field-worker',
    isSelfRegistrable: true,
  ),
  beneficiary(
    wireValue: 'beneficiary',
    routeSegment: 'beneficiary',
    isSelfRegistrable: true,
  );

  const UserRole({
    required this.wireValue,
    required this.routeSegment,
    required this.isSelfRegistrable,
  });

  final String wireValue;
  final String routeSegment;
  final bool isSelfRegistrable;

  String get dashboardPath => '/dashboard/$routeSegment';

  /// Only superAdmin (authorized confidential ombuds/admin oversight) may view
  /// the anonymized confidential complaint review queue.
  bool get canReviewConfidentialComplaints => this == UserRole.superAdmin;

  /// Roles authorized to scan & verify beneficiary QR codes.
  bool get canScanBeneficiaryQr =>
      this == UserRole.organizationManager ||
      this == UserRole.shelterManager ||
      this == UserRole.fieldWorker ||
      this == UserRole.superAdmin;

  static List<UserRole> get selfRegistrableRoles =>
      values.where((role) => role.isSelfRegistrable).toList(growable: false);

  static UserRole? tryParse(String? raw) {
    if (raw == null) return null;
    final normalized = raw
        .trim()
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (match) => '${match.group(1)}_${match.group(2)}',
        )
        .toLowerCase()
        .replaceAll(RegExp(r'[\s\-]+'), '_');

    return switch (normalized) {
      'super_admin' || 'superadmin' || 'admin' => UserRole.superAdmin,
      'shelter_manager' || 'sheltermanager' => UserRole.shelterManager,
      'organization_manager' ||
      'organizationmanager' ||
      'org_manager' => UserRole.organizationManager,
      'field_worker' || 'fieldworker' => UserRole.fieldWorker,
      'beneficiary' => UserRole.beneficiary,
      _ => null,
    };
  }

  static UserRole fromWireValue(String? raw) {
    final parsed = tryParse(raw);
    if (parsed == null) {
      throw FormatException('Unsupported user role: "$raw"');
    }
    return parsed;
  }

  static UserRole? fromDashboardPath(String path) {
    final normalizedPath = path.split('?').first;
    for (final role in values) {
      if (normalizedPath == role.dashboardPath ||
          normalizedPath.startsWith('${role.dashboardPath}/')) {
        return role;
      }
    }
    return null;
  }
}
