import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/contracts/smart_providers.dart';
import '../models/sync_queue_item.dart';
import '../models/sync_result.dart';

/// Synchronization Queue, Status & Conflict Resolution screen.
///
/// Allows operators to inspect pending/failed/conflicted offline records,
/// trigger manual sync or retries, and resolve HTTP 409 conflicts explicitly
/// without silently overwriting server data.
class SyncQueueScreen extends ConsumerStatefulWidget {
  const SyncQueueScreen({super.key});

  @override
  ConsumerState<SyncQueueScreen> createState() => _SyncQueueScreenState();
}

class _SyncQueueScreenState extends ConsumerState<SyncQueueScreen> {
  SyncDashboardState? _dashboard;
  List<SyncQueueItem> _items = const <SyncQueueItem>[];
  bool _loading = true;
  bool _runningSync = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _loading = true);
    final engine = ref.read(offlineSyncEngineProvider);
    final store = ref.read(offlineStoreProvider);
    final dashboard = await engine.getDashboardState();
    final items = await store.getSyncQueueItems();
    if (!mounted) return;
    setState(() {
      _dashboard = dashboard;
      _items = items;
      _loading = false;
    });
  }

  Future<void> _runSync({bool forceRetryFailed = false}) async {
    setState(() => _runningSync = true);
    try {
      final engine = ref.read(offlineSyncEngineProvider);
      final summary = await engine.synchronize(
        forceRetryFailed: forceRetryFailed,
      );
      await _refresh();
      if (!mounted) return;
      final message = summary.skippedOffline
          ? 'Offline: local data preserved in SQLite queue.'
          : 'Synced ${summary.syncedCount}, Failed ${summary.failedCount}, Conflicts ${summary.conflictCount}.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } finally {
      if (mounted) setState(() => _runningSync = false);
    }
  }

  Future<void> _retrySingle(SyncQueueItem item) async {
    setState(() => _runningSync = true);
    try {
      final engine = ref.read(offlineSyncEngineProvider);
      await engine.retryItem(item.id);
      await _refresh();
    } finally {
      if (mounted) setState(() => _runningSync = false);
    }
  }

  Future<void> _showConflictDialog(SyncQueueItem item) async {
    final choice = await showDialog<ConflictResolutionChoice>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Sync Conflict Detected'),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Server data has changed since this offline record was captured. '
                  'AccessBridge never silently overwrites server data. Choose how to proceed:',
                ),
                const SizedBox(height: 12),
                const Text(
                  'Local Submitted Data:',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  const JsonEncoder.withIndent('  ').convert(item.payload),
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                ),
                if (item.serverSnapshot != null) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Current Server Snapshot:',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    const JsonEncoder.withIndent(
                      '  ',
                    ).convert(item.serverSnapshot),
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(
                context,
              ).pop(ConflictResolutionChoice.keepForSupervisorReview),
              child: const Text('Keep Paused'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(
                context,
              ).pop(ConflictResolutionChoice.acceptServerSnapshot),
              child: const Text('Accept Server'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(
                context,
              ).pop(ConflictResolutionChoice.resubmitWithReviewedChanges),
              child: const Text('Re-queue Reviewed Copy'),
            ),
          ],
        );
      },
    );

    if (choice == null) return;
    final engine = ref.read(offlineSyncEngineProvider);
    await engine.resolveConflict(
      queueItemId: item.id,
      choice: choice,
      baseServerVersion: item.serverSnapshot?['version']?.toString(),
    );
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dashboard = _dashboard;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline Sync Queue'),
        actions: [
          IconButton(
            onPressed: _runningSync ? null : _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh queue',
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (dashboard != null) _buildSummaryHeader(theme, dashboard),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          key: const Key('sync_now_button'),
                          onPressed: _runningSync ? null : () => _runSync(),
                          icon: const Icon(Icons.cloud_upload_outlined),
                          label: Text(_runningSync ? 'Syncing...' : 'Sync Now'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('retry_failed_button'),
                          onPressed: _runningSync
                              ? null
                              : () => _runSync(forceRetryFailed: true),
                          icon: const Icon(Icons.replay),
                          label: const Text('Retry Failed'),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _items.isEmpty
                      ? const Center(
                          child: Text('No offline operations in the queue.'),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: _items.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 10),
                          itemBuilder: (context, index) =>
                              _buildQueueCard(theme, _items[index]),
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildSummaryHeader(ThemeData theme, SyncDashboardState state) {
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  state.isOnline ? Icons.wifi : Icons.wifi_off,
                  color: state.isOnline ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 8),
                Text(
                  state.isOnline ? 'Online' : 'Offline Mode Active',
                  style: theme.textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _metricChip('Pending', state.pendingCount, Colors.blueGrey),
                _metricChip('Failed', state.failedCount, Colors.red),
                _metricChip('Conflicts', state.conflictCount, Colors.amber),
                _metricChip('Synced', state.syncedCount, Colors.green),
              ],
            ),
            if (state.lastMessage != null) ...[
              const SizedBox(height: 8),
              Text(state.lastMessage!, style: theme.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metricChip(String label, int count, Color accent) {
    return Chip(
      label: Text('$label: $count'),
      side: BorderSide(color: accent.withValues(alpha: 0.5)),
    );
  }

  Widget _buildQueueCard(ThemeData theme, SyncQueueItem item) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${item.operationType.wireValue} (${item.httpMethod})',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Chip(label: Text(item.status.wireValue)),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Idempotency Key: ${item.idempotencyKey}',
              style: theme.textTheme.bodySmall,
            ),
            Text(
              'Endpoint: ${item.endpoint} • Retries: ${item.retryCount}/${item.maxRetries}',
              style: theme.textTheme.bodySmall,
            ),
            if (item.lastError != null) ...[
              const SizedBox(height: 6),
              Text(
                item.lastError!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ],
            if (item.status == SyncQueueStatus.failed ||
                item.status == SyncQueueStatus.conflict) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (item.status == SyncQueueStatus.failed)
                    OutlinedButton.icon(
                      onPressed: _runningSync ? null : () => _retrySingle(item),
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Retry'),
                    ),
                  if (item.status == SyncQueueStatus.conflict)
                    FilledButton.icon(
                      onPressed: () => _showConflictDialog(item),
                      icon: const Icon(Icons.compare_arrows, size: 16),
                      label: const Text('Resolve Conflict'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
