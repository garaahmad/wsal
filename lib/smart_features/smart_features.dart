// Public barrel export for AccessBridge smart & offline-first mobile modules.

// Core contracts & utilities
export 'core/contracts/smart_api_client.dart';
export 'core/contracts/smart_endpoints.dart';
export 'core/contracts/smart_exceptions.dart';
export 'core/contracts/smart_permissions.dart';
export 'core/contracts/smart_providers.dart';
export 'core/utils/arabic_text_utils.dart';
export 'core/utils/json_parsing.dart';

// Feature 1 — AI Complaint Formatter
export 'ai_complaint/data/ai_complaint_repository.dart';
export 'ai_complaint/models/complaint_draft.dart';
export 'ai_complaint/presentation/ai_complaint_screen.dart';

// Feature 2 — OCR Document Import
export 'ocr_import/data/document_picker_service.dart';
export 'ocr_import/data/ocr_repository.dart';
export 'ocr_import/models/ocr_document_models.dart';
export 'ocr_import/presentation/ocr_import_screen.dart';

// Feature 3 — Duplicate Detection
export 'duplicate_detection/data/duplicate_repository.dart';
export 'duplicate_detection/models/duplicate_warning.dart';
export 'duplicate_detection/presentation/duplicate_review_screen.dart';
export 'duplicate_detection/presentation/duplicate_warning_card.dart';

// Feature 4 — Offline-First Mode & Synchronization
export 'offline/models/offline_record.dart';
export 'offline/models/sync_queue_item.dart';
export 'offline/models/sync_result.dart';
export 'offline/presentation/offline_forms_screen.dart';
export 'offline/presentation/sync_queue_screen.dart';
export 'offline/storage/offline_database.dart';
export 'offline/storage/offline_store.dart';
export 'offline/sync/connectivity_monitor.dart';
export 'offline/sync/sync_engine.dart';

// Feature 5 — QR Security
export 'qr_security/data/qr_security_repository.dart';
export 'qr_security/models/qr_models.dart';
export 'qr_security/presentation/qr_matrix_widget.dart';
export 'qr_security/presentation/qr_security_screen.dart';

// Feature 6 — Smart Notifications
export 'notifications/data/notifications_repository.dart';
export 'notifications/data/push_notification_bridge.dart';
export 'notifications/models/smart_notification.dart';
export 'notifications/presentation/notifications_screen.dart';

// Feature 7 — Coverage Analytics
export 'analytics/data/analytics_repository.dart';
export 'analytics/models/coverage_analytics.dart';
export 'analytics/presentation/coverage_analytics_screen.dart';

// Feature 8 — Map Integration
export 'map_integration/data/operational_map_repository.dart';
export 'map_integration/models/operational_location.dart';
export 'map_integration/presentation/operational_map_screen.dart';

// Routing & standalone shell
export 'smart_features_app.dart';
export 'smart_features_routes.dart';
