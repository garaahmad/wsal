import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../../shared/widgets/demo_mode_banner.dart';
import '../providers/notifications_provider.dart';

/// Feature 10: In-App Notification Center integrated into Core's [DashboardShell].
///
/// Supports read/unread filtering, mark-all-read, backend sync via Dio, and
/// deep-linking directly to needs, service requests, aid history, or opportunities.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _unreadOnly = false;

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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final inbox = ref.watch(notificationsInboxProvider);
    final unreadCount = inbox.unreadCount;
    final visibleItems = _unreadOnly
        ? inbox.items.where((item) => !item.isRead).toList(growable: false)
        : inbox.items;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 16, 8),
          child: Row(
            children: <Widget>[
              FilterChip(
                label: Text(l10n.allNotifications),
                selected: !_unreadOnly,
                onSelected: (_) => setState(() => _unreadOnly = false),
              ),
              const SizedBox(width: 8),
              FilterChip(
                label: Text(
                  unreadCount > 0
                      ? '${l10n.unreadOnly} ($unreadCount)'
                      : l10n.unreadOnly,
                ),
                selected: _unreadOnly,
                onSelected: (_) => setState(() => _unreadOnly = true),
              ),
              const Spacer(),
              if (unreadCount > 0)
                TextButton(
                  key: const Key('notifications_mark_all_btn'),
                  onPressed: () => ref
                      .read(notificationsInboxProvider.notifier)
                      .markAllAsRead(),
                  child: Text(l10n.markAllRead),
                ),
            ],
          ),
        ),
        if (inbox.isDemoFallback)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: DemoModeBanner(
              visible: true,
              endpointNotice: inbox.endpointNotice,
            ),
          ),
        Expanded(
          child: visibleItems.isEmpty
              ? AppEmptyState(
                  icon: Icons.notifications_none_rounded,
                  title: l10n.notificationsEmptyTitle,
                  subtitle: l10n.notificationsEmptyBody,
                )
              : RefreshIndicator(
                  onRefresh: () => ref
                      .read(notificationsInboxProvider.notifier)
                      .refresh(),
                  child: ListView.separated(
                    padding:
                        const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
                    itemCount: visibleItems.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final item = visibleItems[index];
                      final timestamp = DateFormat.MMMd(
                        l10n.locale.languageCode,
                      ).add_jm().format(item.createdAt);

                      return AppCard(
                        key: Key('notification_item_${item.id}'),
                        backgroundColor: item.isRead
                            ? theme.colorScheme.surface
                            : theme.colorScheme.primaryContainer.withValues(
                                alpha: 0.25,
                              ),
                        onTap: () async {
                          await ref
                              .read(notificationsInboxProvider.notifier)
                              .markAsRead(item.id);
                          if (context.mounted &&
                              item.deepLinkRoute.isNotEmpty) {
                            context.push(item.deepLinkRoute);
                          }
                        },
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primaryContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                _iconForCategory(item.category),
                                color: theme.colorScheme.onPrimaryContainer,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Row(
                                    children: <Widget>[
                                      Expanded(
                                        child: Text(
                                          item.title,
                                          style: theme.textTheme.titleSmall,
                                        ),
                                      ),
                                      if (!item.isRead)
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: theme.colorScheme.primary,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    item.body,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      color: theme.colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    timestamp,
                                    style: theme.textTheme.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.chevron_right_rounded, size: 20),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
