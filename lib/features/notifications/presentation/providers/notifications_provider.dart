import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/data/access_bridge_repository.dart';
import '../../../../shared/models/feature_models.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import '../../domain/models/app_notification.dart';

/// Unified notification inbox state integrated with Core auth + backend API
/// (`/notifications`) and deep-link metadata for requests, needs, aid, and opportunities.
class NotificationsInboxState {
  const NotificationsInboxState({
    required this.items,
    this.isLoading = false,
    this.isDemoFallback = false,
    this.endpointNotice,
    this.error,
  });

  final List<AppNotificationItem> items;
  final bool isLoading;
  final bool isDemoFallback;
  final String? endpointNotice;
  final Object? error;

  int get unreadCount => items.where((item) => !item.isRead).length;
}

class NotificationsInboxNotifier extends Notifier<NotificationsInboxState> {
  @override
  NotificationsInboxState build() {
    final user = ref.watch(authControllerProvider.select((s) => s.user));
    if (user == null) {
      return const NotificationsInboxState(items: <AppNotificationItem>[]);
    }

    // Load immediately via real repository (falls back cleanly to preview adapter when unreachable in non-prod).
    Future<void>.microtask(refresh);
    final seed = ref.read(demoFallbackStoreProvider).notifications;
    return NotificationsInboxState(
      items: List<AppNotificationItem>.unmodifiable(seed),
      isLoading: true,
    );
  }

  Future<void> refresh() async {
    try {
      final result = await ref
          .read(accessBridgeRepositoryProvider)
          .fetchNotifications();
      state = NotificationsInboxState(
        items: result.data,
        isLoading: false,
        isDemoFallback: result.isDemoFallback,
        endpointNotice: result.notice,
      );
    } catch (err) {
      state = NotificationsInboxState(
        items: state.items,
        isLoading: false,
        error: err,
      );
    }
  }

  Future<void> markAsRead(String id) async {
    state = NotificationsInboxState(
      items: state.items
          .map((item) => item.id == id ? item.copyWith(isRead: true) : item)
          .toList(growable: false),
      isDemoFallback: state.isDemoFallback,
      endpointNotice: state.endpointNotice,
    );
    try {
      await ref.read(accessBridgeRepositoryProvider).markNotificationRead(id);
    } catch (_) {
      // Optimistic state preserved; refresh reconciles with backend.
    }
  }

  Future<void> markAllAsRead() async {
    state = NotificationsInboxState(
      items: state.items
          .map((item) => item.isRead ? item : item.copyWith(isRead: true))
          .toList(growable: false),
      isDemoFallback: state.isDemoFallback,
      endpointNotice: state.endpointNotice,
    );
    try {
      await ref
          .read(accessBridgeRepositoryProvider)
          .markAllNotificationsRead();
    } catch (_) {
      // Optimistic state preserved.
    }
  }
}

final notificationsInboxProvider =
    NotifierProvider<NotificationsInboxNotifier, NotificationsInboxState>(
      NotificationsInboxNotifier.new,
    );

/// Compatibility projection preserving Core's `notificationsProvider` API.
final notificationsProvider = Provider<List<AppNotification>>((ref) {
  final inbox = ref.watch(notificationsInboxProvider);
  return inbox.items
      .map(
        (item) => AppNotification(
          id: item.id,
          titleEn: item.title,
          titleAr: item.title,
          bodyEn: item.body,
          bodyAr: item.body,
          createdAt: item.createdAt,
          isRead: item.isRead,
          category: item.category == 'service_request' || item.category == 'need'
              ? NotificationCategory.operations
              : NotificationCategory.system,
        ),
      )
      .toList(growable: false);
});

final unreadNotificationsCountProvider = Provider<int>((ref) {
  return ref.watch(notificationsInboxProvider).unreadCount;
});
