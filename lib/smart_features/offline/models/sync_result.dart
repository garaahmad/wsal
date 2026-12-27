import '../../duplicate_detection/models/duplicate_warning.dart';

/// Explicit human resolution choices when the backend reports a 409 conflict.
///
/// Server data is NEVER silently overwritten; the operator must explicitly pick
/// how to resolve the divergence.
enum ConflictResolutionChoice {
  /// Accept the authoritative server snapshot and preserve local edits in audit notes.
  acceptServerSnapshot,

  /// Submit a newly versioned client revision with a fresh idempotency key after review.
  resubmitWithReviewedChanges,

  /// Keep paused locally for supervisor review without touching the server.
  keepForSupervisorReview,
}

/// Summary of a synchronization run across the pending SQLite queue.
class SyncRunSummary {
  const SyncRunSummary({
    required this.processedCount,
    required this.syncedCount,
    required this.failedCount,
    required this.conflictCount,
    required this.skippedOffline,
    required this.duplicateWarnings,
    required this.completedAt,
  });

  final int processedCount;
  final int syncedCount;
  final int failedCount;
  final int conflictCount;
  final bool skippedOffline;
  final List<DuplicateWarning> duplicateWarnings;
  final DateTime completedAt;

  bool get hasIssues => failedCount > 0 || conflictCount > 0;
}

/// Snapshot of overall offline queue health for status badges and dashboards.
class SyncDashboardState {
  const SyncDashboardState({
    required this.isOnline,
    required this.isSyncing,
    required this.pendingCount,
    required this.failedCount,
    required this.conflictCount,
    required this.syncedCount,
    this.lastSyncedAt,
    this.lastMessage,
  });

  final bool isOnline;
  final bool isSyncing;
  final int pendingCount;
  final int failedCount;
  final int conflictCount;
  final int syncedCount;
  final DateTime? lastSyncedAt;
  final String? lastMessage;

  int get actionableCount => pendingCount + failedCount + conflictCount;

  SyncDashboardState copyWith({
    bool? isOnline,
    bool? isSyncing,
    int? pendingCount,
    int? failedCount,
    int? conflictCount,
    int? syncedCount,
    DateTime? lastSyncedAt,
    String? lastMessage,
  }) {
    return SyncDashboardState(
      isOnline: isOnline ?? this.isOnline,
      isSyncing: isSyncing ?? this.isSyncing,
      pendingCount: pendingCount ?? this.pendingCount,
      failedCount: failedCount ?? this.failedCount,
      conflictCount: conflictCount ?? this.conflictCount,
      syncedCount: syncedCount ?? this.syncedCount,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      lastMessage: lastMessage ?? this.lastMessage,
    );
  }
}
