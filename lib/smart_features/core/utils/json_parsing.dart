import '../contracts/smart_exceptions.dart';

/// Defensive JSON parsing utilities that throw [SmartInvalidResponseException]
/// instead of unhandled [TypeError]s when backend responses are malformed.
abstract final class SmartJson {
  static Map<String, dynamic> asMap(dynamic value, {required String context}) {
    if (value is Map<String, dynamic>) {
      return value;
    }
    if (value is Map) {
      return Map<String, dynamic>.from(value);
    }
    throw SmartInvalidResponseException(
      message: 'Invalid $context payload: expected a JSON object.',
    );
  }

  static List<Map<String, dynamic>> asMapList(
    dynamic value, {
    required String context,
  }) {
    if (value is! List) {
      throw SmartInvalidResponseException(
        message: 'Invalid $context payload: expected a JSON list.',
      );
    }
    final result = <Map<String, dynamic>>[];
    for (final item in value) {
      result.add(asMap(item, context: '$context item'));
    }
    return result;
  }

  static String requireString(
    Map<String, dynamic> json,
    String key, {
    List<String> aliases = const <String>[],
    required String context,
  }) {
    final value = optionalString(json, key, aliases: aliases);
    if (value == null || value.isEmpty) {
      throw SmartInvalidResponseException(
        message: 'Missing required string field "$key" in $context.',
      );
    }
    return value;
  }

  static String? optionalString(
    Map<String, dynamic> json,
    String key, {
    List<String> aliases = const <String>[],
  }) {
    final keys = <String>[key, ...aliases];
    for (final candidate in keys) {
      final raw = json[candidate];
      if (raw is String) {
        final trimmed = raw.trim();
        if (trimmed.isNotEmpty) return trimmed;
      } else if (raw is num || raw is bool) {
        return raw.toString();
      }
    }
    return null;
  }

  static int optionalInt(
    Map<String, dynamic> json,
    String key, {
    List<String> aliases = const <String>[],
    int fallback = 0,
  }) {
    final keys = <String>[key, ...aliases];
    for (final candidate in keys) {
      final raw = json[candidate];
      if (raw is int) return raw;
      if (raw is num) return raw.toInt();
      if (raw is String) {
        final parsed = int.tryParse(raw.trim());
        if (parsed != null) return parsed;
      }
    }
    return fallback;
  }

  static double optionalDouble(
    Map<String, dynamic> json,
    String key, {
    List<String> aliases = const <String>[],
    double fallback = 0.0,
  }) {
    final keys = <String>[key, ...aliases];
    for (final candidate in keys) {
      final raw = json[candidate];
      if (raw is double) return raw;
      if (raw is num) return raw.toDouble();
      if (raw is String) {
        final parsed = double.tryParse(raw.trim());
        if (parsed != null) return parsed;
      }
    }
    return fallback;
  }

  static bool optionalBool(
    Map<String, dynamic> json,
    String key, {
    List<String> aliases = const <String>[],
    bool fallback = false,
  }) {
    final keys = <String>[key, ...aliases];
    for (final candidate in keys) {
      final raw = json[candidate];
      if (raw is bool) return raw;
      if (raw is int) return raw != 0;
      if (raw is String) {
        final normalized = raw.trim().toLowerCase();
        if (normalized == 'true' || normalized == '1') return true;
        if (normalized == 'false' || normalized == '0') return false;
      }
    }
    return fallback;
  }

  static DateTime? optionalDateTime(
    Map<String, dynamic> json,
    String key, {
    List<String> aliases = const <String>[],
  }) {
    final raw = optionalString(json, key, aliases: aliases);
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  static List<String> optionalStringList(
    Map<String, dynamic> json,
    String key, {
    List<String> aliases = const <String>[],
  }) {
    final keys = <String>[key, ...aliases];
    for (final candidate in keys) {
      final raw = json[candidate];
      if (raw is List) {
        return raw
            .where((e) => e != null && e.toString().trim().isNotEmpty)
            .map((e) => e.toString().trim())
            .toList(growable: false);
      }
    }
    return const <String>[];
  }
}
