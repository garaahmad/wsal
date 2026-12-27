import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/contracts/smart_providers.dart';
import '../models/smart_notification.dart';

/// In-app Smart Notifications Center with read/unread state and deep-link navigation.
class SmartNotificationsScreen extends ConsumerStatefulWidget {
  const SmartNotificationsScreen({
    super.key,
    this.onNavigateToRoute,
  });

  /// Callback invoked when the user taps a notification carrying a [routeTarget].
  final void Function(String routeTarget)? onNavigateToRoute;

  @override
  ConsumerState<SmartNotificationsScreen> createState() =>
      _SmartNotificationsScreenState();
}

class _SmartNotificationsScreenState
    extends ConsumerState<SmartNotificationsScreen> {
  List<SmartNotification> _notifications = const <SmartNotification>[];
  bool _unreadOnly = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = ref.read(smartNotificationsRepositoryProvider);
      final items = await repo.fetchNotifications();
      if (!mounted) return;
      setState(() {
        _notifications = items;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load notifications: $error';
        _loading = false;
      });
    }
  }

  Future<void> _handleNotificationTap(SmartNotification item) async {
    if (!item.isRead) {
      final repo = ref.read(smartNotificationsRepositoryProvider);
      await repo.markAsRead(item.id);
      if (mounted) {
        setState(() {
          _notifications = _notifications
              .map((n) => n.id == item.id ? n.copyWith(isRead: true) : n)
              .toList(growable: false);
        });
      }
    }
    final target = item.routeTarget;
    if (target != null && target.isNotEmpty) {
      widget.onNavigateToRoute?.call(target);
    }
  }

  Future<void> _markAllRead() async {
    final repo = ref.read(smartNotificationsRepositoryProvider);
    await repo.markAllAsRead();
    if (!mounted) return;
    setState(() {
      _notifications = _notifications
          .map((n) => n.copyWith(isRead: true))
          .toList(growable: false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pushBridge = ref.read(smartNotificationsRepositoryProvider).pushBridge;
    final unreadCount = _notifications.where((n) => !n.isRead).length;
    final visible = _unreadOnly
        ? _notifications.where((n) => !n.isRead).toList(growable: false)
        : _notifications;

    return Scaffold(
      appBar: AppBar(
        title: Text('Notifications${unreadCount > 0 ? " ($unreadCount)" : ""}'),
        actions: [
          if (unreadCount > 0)
            TextButton(
              key: const Key('mark_all_read_button'),
              onPressed: _markAllRead,
              child: const Text('Mark All Read'),
            ),
          IconButton(
            onPressed: _loadNotifications,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: theme.colorScheme.surfaceContainerLow,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Icon(
                  pushBridge.isInfrastructureConfigured
                      ? Icons.notifications_active_outlined
                      : Icons.notifications_paused_outlined,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    pushBridge.statusDescription,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Row(
              children: [
                FilterChip(
                  label: Text('All (${_notifications.length})'),
                  selected: !_unreadOnly,
                  onSelected: (_) => setState(() => _unreadOnly = false),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text('Unread ($unreadCount)'),
                  selected: _unreadOnly,
                  onSelected: (_) => setState(() => _unreadOnly = true),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(child: Text(_error!))
                : visible.isEmpty
                ? const Center(child: Text('No notifications to display.'))
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final item = visible[index];
                      return Card(
                        color: item.isRead
                            ? null
                            : theme.colorScheme.primaryContainer.withValues(
                                alpha: 0.25,
                              ),
                        child: ListTile(
                          key: Key('notification_tile_${item.id}'),
                          leading: Icon(_iconForCategory(item.category)),
                          title: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  item.title,
                                  style: TextStyle(
                                    fontWeight: item.isRead
                                        ? FontWeight.normal
                                        : FontWeight.bold,
                                  ),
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
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 4),
                              Text(item.body),
                              if (item.routeTarget != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Tap to open: ${item.routeTarget}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          onTap: () => _handleNotificationTap(item),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  IconData _iconForCategory(SmartNotificationCategory category) {
    return switch (category) {
      SmartNotificationCategory.syncConflict => Icons.sync_problem,
      SmartNotificationCategory.duplicateAlert => Icons.content_copy,
      SmartNotificationCategory.complaintUpdate => Icons.support_agent,
      SmartNotificationCategory.aidDistribution => Icons.volunteer_activism,
      SmartNotificationCategory.ocrReview => Icons.document_scanner_outlined,
      SmartNotificationCategory.system => Icons.notifications_outlined,
    };
  }
}
