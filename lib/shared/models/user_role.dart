/// Roles supported by AccessBridge.
///
/// SECURITY NOTE:
/// Client-side role checks exist strictly to tailor UX and navigation.
/// All authorization decisions and sensitive actions MUST be enforced by the
/// backend API using the authenticated bearer token.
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

  /// Canonical backend wire identifier (e.g. `shelter_manager`).
  final String wireValue;

  /// URL path segment for this role's dashboard route.
  final String routeSegment;

  /// Whether a user can request this role during self-registration.
  /// Final role assignment is always verified and enforced by the backend.
  final bool isSelfRegistrable;

  /// Primary dashboard path for this role.
  String get dashboardPath => '/dashboard/$routeSegment';

  /// Roles available for self-registration requests (excludes `superAdmin`).
  static List<UserRole> get selfRegistrableRoles =>
      values.where((role) => role.isSelfRegistrable).toList(growable: false);

  /// Parses backend wire strings safely without silently escalating privileges.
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
      'org_manager' =>
        UserRole.organizationManager,
      'field_worker' || 'fieldworker' => UserRole.fieldWorker,
      'beneficiary' => UserRole.beneficiary,
      _ => null,
    };
  }

  /// Parses [raw] or throws [FormatException] when the role is unrecognized.
  static UserRole fromWireValue(String? raw) {
    final parsed = tryParse(raw);
    if (parsed == null) {
      throw FormatException('Unsupported user role: "$raw"');
    }
    return parsed;
  }

  /// Resolves the role associated with a `/dashboard/<segment>` route path.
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
