import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_localizations.dart';
import '../../../shared/data/access_bridge_repository.dart';
import '../../../shared/widgets/demo_mode_banner.dart';
import '../../../shared/widgets/state_views.dart';
import '../../shared/feature_providers.dart';

/// Feature 10: In-App Notifications
///
/// Supports read/unread status, mark-all-read, and deep links directly
/// to relevant needs, service requests, aid history, or opportunities.
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  IconData _iconForCategory(String category) {
    return switch (category) {
      'service_request' => Icons.support_agent_outlined,
      'need' => Icons.inventory_2_outlined,
      'aid' => Icons.volunteer_activism_outlined,
      'opportunity' => Icons.workspace_premium_outlined,
      _ => Icons.notifications_outlined,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = context.s;
    final theme = Theme.of(context);
    final notificationsAsync = ref.watch(notificationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(s.notifications),
        actions: [
          TextButton(
            key: const Key('notifications_mark_all_btn'),
            onPressed: () async {
              await ref
                  .read(accessBridgeRepositoryProvider)
                  .markAllNotificationsRead();
              ref.invalidate(notificationsProvider);
              ref.invalidate(beneficiaryDashboardProvider);
            },
            child: Text(s.tr('Mark all read', 'تحديد الكل كمقروء')),
          ),
        ],
      ),
      body: notificationsAsync.when(
        loading: () => const LoadingStateView(),
        error: (err, _) => ErrorStateView(
          error: err,
          onRetry: () => ref.invalidate(notificationsProvider),
        ),
        data: (result) {
          final items = result.data;

          if (items.isEmpty) {
            return EmptyStateView(
              icon: Icons.notifications_none_rounded,
              title: s.tr('No notifications yet', 'لا توجد إشعارات بعد'),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(notificationsProvider),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DemoModeBanner(visible: result.isDemoFallback),
                ...items.map((item) {
                  final isUnread = !item.isRead;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      color: isUnread
                          ? theme.colorScheme.primaryContainer.withValues(
                              alpha: 0.3,
                            )
                          : null,
                      child: ListTile(
                        key: Key('notification_item_${item.id}'),
                        leading: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            CircleAvatar(
                              backgroundColor: isUnread
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.surfaceContainerHighest,
                              foregroundColor: isUnread
                                  ? Colors.white
                                  : theme.colorScheme.onSurfaceVariant,
                              child: Icon(_iconForCategory(item.category)),
                            ),
                            if (isUnread)
                              Positioned(
                                top: -2,
                                right: -2,
                                child: Container(
                                  width: 11,
                                  height: 11,
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.error,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.white,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        title: Text(
                          item.title,
                          style: TextStyle(
                            fontWeight: isUnread
                                ? FontWeight.w800
                                : FontWeight.w600,
                          ),
                        ),
                        subtitle: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.body),
                              const SizedBox(height: 6),
                              Text(
                                '${DateFormat.MMMd().add_jm().format(item.createdAt)} • ${isUnread ? s.tr('Unread', 'غير مقروء') : s.tr('Read', 'مقروء')}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () async {
                          if (isUnread) {
                            await ref
                                .read(accessBridgeRepositoryProvider)
                                .markNotificationRead(item.id);
                            ref.invalidate(notificationsProvider);
                            ref.invalidate(beneficiaryDashboardProvider);
                          }
                          if (context.mounted) {
                            context.push(item.deepLinkRoute);
                          }
                        },
                      ),
                    ),
                  );
                }),
              ],
            ),
          );
        },
      ),
    );
  }
}
