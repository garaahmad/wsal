import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// SQLite database manager for AccessBridge offline-first persistence.
///
/// Supports production Android SQLite via `sqflite` and deterministic in-memory
/// or file-backed test execution via `sqflite_common_ffi` by injecting
/// [databaseFactory] and [customDatabasePath].
class AccessBridgeOfflineDatabase {
  AccessBridgeOfflineDatabase({
    DatabaseFactory? factory,
    this._customDatabasePath,
  }) : _factory = factory ?? databaseFactory;

  static const String defaultDatabaseName = 'accessbridge_offline_v1.db';
  static const int schemaVersion = 1;

  final DatabaseFactory _factory;
  final String? _customDatabasePath;
  Database? _database;

  Future<Database> get database async {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return existing;
    }

    final dbPath = _customDatabasePath ??
        p.join(await _factory.getDatabasesPath(), defaultDatabaseName);

    _database = await _factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: schemaVersion,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: _onCreate,
      ),
    );
    return _database!;
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE offline_records (
        local_id TEXT PRIMARY KEY,
        record_type TEXT NOT NULL,
        idempotency_key TEXT NOT NULL UNIQUE,
        payload_json TEXT NOT NULL,
        sync_status TEXT NOT NULL,
        server_id TEXT,
        server_version TEXT,
        conflict_server_json TEXT,
        last_error TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_offline_records_type_status
      ON offline_records (record_type, sync_status)
    ''');

    await db.execute('''
      CREATE TABLE sync_queue (
        id TEXT PRIMARY KEY,
        local_record_id TEXT NOT NULL,
        operation_type TEXT NOT NULL,
        endpoint TEXT NOT NULL,
        http_method TEXT NOT NULL,
        idempotency_key TEXT NOT NULL UNIQUE,
        payload_json TEXT NOT NULL,
        status TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        max_retries INTEGER NOT NULL DEFAULT 5,
        next_retry_at TEXT,
        last_error TEXT,
        server_snapshot_json TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_sync_queue_status_created
      ON sync_queue (status, created_at)
    ''');

    await db.execute('''
      CREATE TABLE duplicate_warnings (
        id TEXT PRIMARY KEY,
        warning_type TEXT NOT NULL,
        review_status TEXT NOT NULL,
        confidence REAL NOT NULL,
        summary TEXT NOT NULL,
        source_record_json TEXT NOT NULL,
        matching_records_json TEXT NOT NULL,
        review_notes TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE cached_notifications (
        id TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL,
        is_read INTEGER NOT NULL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE cached_snapshots (
        cache_key TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');
  }

  Future<void> close() async {
    final db = _database;
    _database = null;
    if (db != null && db.isOpen) {
      await db.close();
    }
  }
}
