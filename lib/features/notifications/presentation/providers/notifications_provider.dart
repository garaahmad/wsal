import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../auth/presentation/providers/auth_controller.dart';
import '../../domain/models/app_notification.dart';

/// State controller managing the signed-in user's notification inbox.
class NotificationsNotifier extends Notifier<List<AppNotification>> {
  @override
  List<AppNotification> build() {
    final user = ref.watch(authControllerProvider.select((s) => s.user));
    if (user == null) {
      return const <AppNotification>[];
    }

    final now = DateTime.now();
    return <AppNotification>[
      AppNotification(
        id: 'notif-security-1',
        titleEn: 'Encrypted session active',
        titleAr: 'الجلسة المشفّرة نشطة',
        bodyEn:
            'Your AccessBridge credentials are stored using hardware-backed encryption.',
        bodyAr:
            'يتم حفظ بيانات جلستك في AccessBridge باستخدام التشفير الآمن على الجهاز.',
        createdAt: now.subtract(const Duration(minutes: 12)),
        category: NotificationCategory.security,
      ),
      AppNotification(
        id: 'notif-ops-2',
        titleEn: 'Role workspace synchronized',
        titleAr: 'تمت مزامنة مساحة العمل',
        bodyEn:
            'Your navigation and operational alerts reflect your verified backend role.',
        bodyAr:
            'تعكس قوائم التنقل والتنبيهات التشغيلية دورك الموثّق من الخادم.',
        createdAt: now.subtract(const Duration(hours: 2)),
        category: NotificationCategory.operations,
      ),
    ];
  }

  void markAsRead(String id) {
    state = state
        .map((item) => item.id == id ? item.copyWith(isRead: true) : item)
        .toList(growable: false);
  }

  void markAllAsRead() {
    state = state
        .map((item) => item.isRead ? item : item.copyWith(isRead: true))
        .toList(growable: false);
  }

  void clearAll() {
    state = const <AppNotification>[];
  }
}

final notificationsProvider =
    NotifierProvider<NotificationsNotifier, List<AppNotification>>(
  NotificationsNotifier.new,
);

final unreadNotificationsCountProvider = Provider<int>((ref) {
  return ref
      .watch(notificationsProvider)
      .where((item) => !item.isRead)
      .length;
});
