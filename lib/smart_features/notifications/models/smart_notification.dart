import '../../core/utils/json_parsing.dart';

/// Category of an AccessBridge smart notification.
enum SmartNotificationCategory {
  syncConflict('sync_conflict'),
  duplicateAlert('duplicate_alert'),
  complaintUpdate('complaint_update'),
  aidDistribution('aid_distribution'),
  ocrReview('ocr_review'),
  system('system');

  const SmartNotificationCategory(this.wireValue);
  final String wireValue;

  static SmartNotificationCategory fromWireValue(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    return values.firstWhere(
      (value) => value.wireValue == normalized,
      orElse: () => SmartNotificationCategory.system,
    );
  }
}

/// In-app notification model synchronized with backend `/notifications`
/// and cached locally in SQLite.
class SmartNotification {
  const SmartNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.category,
    required this.isRead,
    required this.createdAt,
    this.routeTarget,
    this.metadata = const <String, dynamic>{},
  });

  final String id;
  final String title;
  final String body;
  final SmartNotificationCategory category;
  final bool isRead;
  final DateTime createdAt;
  final String? routeTarget;
  final Map<String, dynamic> metadata;

  SmartNotification copyWith({bool? isRead}) {
    return SmartNotification(
      id: id,
      title: title,
      body: body,
      category: category,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
      routeTarget: routeTarget,
      metadata: metadata,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'title': title,
      'body': body,
      'category': category.wireValue,
      'is_read': isRead,
      'created_at': createdAt.toUtc().toIso8601String(),
      if (routeTarget != null) 'route_target': routeTarget,
      'metadata': metadata,
    };
  }

  factory SmartNotification.fromJson(Map<String, dynamic> json) {
    final rawMeta = json['metadata'];
    return SmartNotification(
      id: SmartJson.requireString(
        json,
        'id',
        aliases: const ['notification_id'],
        context: 'smart_notification',
      ),
      title: SmartJson.requireString(
        json,
        'title',
        context: 'smart_notification',
      ),
      body: SmartJson.requireString(
        json,
        'body',
        aliases: const ['message'],
        context: 'smart_notification',
      ),
      category: SmartNotificationCategory.fromWireValue(
        SmartJson.optionalString(json, 'category', aliases: const ['type']),
      ),
      isRead: SmartJson.optionalBool(json, 'is_read', aliases: const ['read']),
      createdAt:
          SmartJson.optionalDateTime(
            json,
            'created_at',
            aliases: const ['timestamp'],
          ) ??
          DateTime.now().toUtc(),
      routeTarget: SmartJson.optionalString(
        json,
        'route_target',
        aliases: const ['route', 'deep_link'],
      ),
      metadata: rawMeta is Map
          ? Map<String, dynamic>.from(rawMeta)
          : const <String, dynamic>{},
    );
  }
}
