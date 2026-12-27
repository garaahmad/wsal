import 'user_role.dart';

/// Authenticated user domain model shared across features (Core Agent contract).
class UserModel {
  const UserModel({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    this.phone,
    this.organizationName,
    this.shelterName,
    this.avatarUrl,
    this.isVerified = false,
    this.createdAt,
  });

  final String id;
  final String fullName;
  final String email;
  final UserRole role;
  final String? phone;
  final String? organizationName;
  final String? shelterName;
  final String? avatarUrl;
  final bool isVerified;
  final DateTime? createdAt;

  String get initials {
    final parts = fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((segment) => segment.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first.substring(0, 1)}${parts.last.substring(0, 1)}'
        .toUpperCase();
  }

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final rawId = json['id'] ?? json['user_id'] ?? json['_id'];
    final rawName = json['full_name'] ?? json['fullName'] ?? json['name'];
    final rawEmail = json['email'];
    final rawRole = json['role'] is Map
        ? (json['role'] as Map)['name'] ?? (json['role'] as Map)['slug']
        : json['role'];

    if (rawId == null || rawEmail is! String || rawEmail.trim().isEmpty) {
      throw const FormatException('User JSON missing required id or email.');
    }

    final parsedRole = UserRole.fromWireValue(rawRole?.toString());
    final rawCreatedAt = json['created_at'] ?? json['createdAt'];

    return UserModel(
      id: rawId.toString(),
      fullName: (rawName is String && rawName.trim().isNotEmpty)
          ? rawName.trim()
          : rawEmail.split('@').first,
      email: rawEmail.trim(),
      role: parsedRole,
      phone: _readNullableString(json['phone'] ?? json['phone_number']),
      organizationName: _readNullableString(
        json['organization_name'] ?? json['organizationName'],
      ),
      shelterName: _readNullableString(
        json['shelter_name'] ?? json['shelterName'],
      ),
      avatarUrl: _readNullableString(json['avatar_url'] ?? json['avatarUrl']),
      isVerified: (json['is_verified'] ?? json['isVerified'] ?? false) == true,
      createdAt: rawCreatedAt is String ? DateTime.tryParse(rawCreatedAt) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'full_name': fullName,
      'email': email,
      'role': role.wireValue,
      if (phone != null) 'phone': phone,
      if (organizationName != null) 'organization_name': organizationName,
      if (shelterName != null) 'shelter_name': shelterName,
      if (avatarUrl != null) 'avatar_url': avatarUrl,
      'is_verified': isVerified,
      if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
    };
  }

  UserModel copyWith({
    String? id,
    String? fullName,
    String? email,
    UserRole? role,
    String? phone,
    String? organizationName,
    String? shelterName,
    String? avatarUrl,
    bool? isVerified,
    DateTime? createdAt,
  }) {
    return UserModel(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      role: role ?? this.role,
      phone: phone ?? this.phone,
      organizationName: organizationName ?? this.organizationName,
      shelterName: shelterName ?? this.shelterName,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      isVerified: isVerified ?? this.isVerified,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  static String? _readNullableString(dynamic value) {
    if (value is! String) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is UserModel &&
            runtimeType == other.runtimeType &&
            id == other.id &&
            fullName == other.fullName &&
            email == other.email &&
            role == other.role &&
            phone == other.phone &&
            organizationName == other.organizationName &&
            shelterName == other.shelterName &&
            avatarUrl == other.avatarUrl &&
            isVerified == other.isVerified &&
            createdAt == other.createdAt;
  }

  @override
  int get hashCode => Object.hash(
        id,
        fullName,
        email,
        role,
        phone,
        organizationName,
        shelterName,
        avatarUrl,
        isVerified,
        createdAt,
      );
}
