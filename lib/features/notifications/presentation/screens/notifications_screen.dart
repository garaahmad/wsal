import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/localization/app_localizations.dart';
import '../../../../core/routing/route_names.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/models/app_notification.dart';
import '../providers/notifications_provider.dart';

/// Notification center supporting read tracking, unread filter, and empty state.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _unreadOnly = false;

  IconData _iconForCategory(NotificationCategory category) {
    return switch (category) {
      NotificationCategory.security => Icons.shield_outlined,
      NotificationCategory.operations => Icons.campaign_outlined,
      NotificationCategory.system => Icons.notifications_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final allItems = ref.watch(notificationsProvider);
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final visibleItems = _unreadOnly
        ? allItems.where((item) => !item.isRead).toList(growable: false)
        : allItems;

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
                  onPressed: () =>
                      ref.read(notificationsProvider.notifier).markAllAsRead(),
                  child: Text(l10n.markAllRead),
                ),
              IconButton(
                key: const Key('open_smart_notifications_button'),
                tooltip: l10n.isArabic ? 'مزامنة الإشعارات' : 'Synced Inbox',
                icon: const Icon(Icons.cloud_sync_outlined, size: 20),
                onPressed: () => context.push(RouteNames.smartNotifications),
              ),
            ],
          ),
        ),
        Expanded(
          child: visibleItems.isEmpty
              ? AppEmptyState(
                  icon: Icons.notifications_none_rounded,
                  title: l10n.notificationsEmptyTitle,
                  subtitle: l10n.notificationsEmptyBody,
                )
              : ListView.separated(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 24),
                  itemCount: visibleItems.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = visibleItems[index];
                    final title = l10n.isArabic ? item.titleAr : item.titleEn;
                    final body = l10n.isArabic ? item.bodyAr : item.bodyEn;
                    final timestamp = DateFormat.jm(
                      l10n.locale.languageCode,
                    ).format(item.createdAt);

                    return AppCard(
                      backgroundColor: item.isRead
                          ? theme.colorScheme.surface
                          : theme.colorScheme.primaryContainer.withValues(
                              alpha: 0.25,
                            ),
                      onTap: () => ref
                          .read(notificationsProvider.notifier)
                          .markAsRead(item.id),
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
                                        title,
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
                                  body,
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
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
