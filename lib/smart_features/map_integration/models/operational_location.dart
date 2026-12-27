import 'package:latlong2/latlong.dart';

import '../../core/utils/json_parsing.dart';

/// Authorized public/operational humanitarian location types rendered on the map.
enum OperationalLocationType {
  shelter('shelter', 'Shelter'),
  servicePoint('service_point', 'Service Point'),
  humanitarianOrganization('humanitarian_organization', 'Humanitarian Org');

  const OperationalLocationType(this.wireValue, this.displayLabel);
  final String wireValue;
  final String displayLabel;

  static OperationalLocationType? tryParse(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'shelter' || 'shelter_site' => OperationalLocationType.shelter,
      'service_point' || 'distribution_point' || 'clinic' =>
        OperationalLocationType.servicePoint,
      'humanitarian_organization' || 'organization' || 'ngo_office' =>
        OperationalLocationType.humanitarianOrganization,
      _ => null,
    };
  }
}

/// Real-time operational service availability status.
enum ServiceAvailabilityStatus {
  open('open', 'Open'),
  limited('limited', 'Limited Capacity'),
  full('full', 'At Capacity'),
  temporarilyClosed('temporarily_closed', 'Temporarily Closed');

  const ServiceAvailabilityStatus(this.wireValue, this.displayLabel);
  final String wireValue;
  final String displayLabel;

  static ServiceAvailabilityStatus fromWireValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return switch (normalized) {
      'open' || 'available' || 'active' => ServiceAvailabilityStatus.open,
      'limited' || 'partial' => ServiceAvailabilityStatus.limited,
      'full' || 'at_capacity' => ServiceAvailabilityStatus.full,
      _ => ServiceAvailabilityStatus.temporarilyClosed,
    };
  }
}

/// Authorized public or operational location displayed on the AccessBridge map.
///
/// PRIVACY POLICY: Private beneficiary residences or unauthorized personal
/// coordinates are strictly rejected via [tryParseAuthorizedPublic].
class OperationalLocation {
  const OperationalLocation({
    required this.id,
    required this.name,
    required this.type,
    required this.latitude,
    required this.longitude,
    required this.availability,
    required this.visibilityScope,
    required this.servicesOffered,
    this.organizationName,
    this.operatingHours,
    this.publicContactInfo,
  });

  static const Set<String> _authorizedVisibilityScopes = <String>{
    'public',
    'operational',
    'authorized_operational',
  };

  final String id;
  final String name;
  final OperationalLocationType type;
  final double latitude;
  final double longitude;
  final ServiceAvailabilityStatus availability;
  final String visibilityScope;
  final List<String> servicesOffered;
  final String? organizationName;
  final String? operatingHours;
  final String? publicContactInfo;

  LatLng get coordinates => LatLng(latitude, longitude);

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'name': name,
      'type': type.wireValue,
      'latitude': latitude,
      'longitude': longitude,
      'availability': availability.wireValue,
      'visibility': visibilityScope,
      'services_offered': servicesOffered,
      if (organizationName != null) 'organization_name': organizationName,
      if (operatingHours != null) 'operating_hours': operatingHours,
      if (publicContactInfo != null) 'public_contact': publicContactInfo,
    };
  }

  /// Parses an operational location ONLY when it passes strict public/operational
  /// authorization checks. Returns `null` for private or beneficiary-home entries.
  static OperationalLocation? tryParseAuthorizedPublic(
    Map<String, dynamic> json,
  ) {
    final visibility =
        (SmartJson.optionalString(
                  json,
                  'visibility',
                  aliases: const ['visibility_scope', 'access_scope'],
                ) ??
                '')
            .trim()
            .toLowerCase();

    if (!_authorizedVisibilityScopes.contains(visibility)) {
      return null;
    }

    final isPrivateFlag = SmartJson.optionalBool(
      json,
      'is_private_residence',
      aliases: const ['contains_beneficiary_pii', 'is_private'],
    );
    if (isPrivateFlag) {
      return null;
    }

    final type = OperationalLocationType.tryParse(
      SmartJson.optionalString(json, 'type', aliases: const ['location_type']),
    );
    if (type == null) {
      return null;
    }

    final id = SmartJson.optionalString(json, 'id');
    final name = SmartJson.optionalString(json, 'name');
    final lat = SmartJson.optionalDouble(json, 'latitude', aliases: const ['lat'], fallback: double.nan);
    final lng = SmartJson.optionalDouble(json, 'longitude', aliases: const ['lng', 'lon'], fallback: double.nan);

    if (id == null ||
        name == null ||
        !lat.isFinite ||
        !lng.isFinite ||
        lat < -90 ||
        lat > 90 ||
        lng < -180 ||
        lng > 180) {
      return null;
    }

    return OperationalLocation(
      id: id,
      name: name,
      type: type,
      latitude: lat,
      longitude: lng,
      availability: ServiceAvailabilityStatus.fromWireValue(
        SmartJson.optionalString(
          json,
          'availability',
          aliases: const ['service_availability', 'status'],
        ),
      ),
      visibilityScope: visibility,
      servicesOffered: SmartJson.optionalStringList(
        json,
        'services_offered',
        aliases: const ['services'],
      ),
      organizationName: SmartJson.optionalString(
        json,
        'organization_name',
        aliases: const ['operator'],
      ),
      operatingHours: SmartJson.optionalString(json, 'operating_hours'),
      publicContactInfo: SmartJson.optionalString(
        json,
        'public_contact',
        aliases: const ['hotline'],
      ),
    );
  }
}
