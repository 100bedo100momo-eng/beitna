/// Local SQLite engine.
///
/// The app never waits on the network: every screen reads from this database
/// through streams. Writes go to the database first and to a local outbox in
/// the same transaction; the sync engine replays the outbox later.
///
/// The schema is versioned and migrations are additive only — an update must
/// never lose a household's ledger.
library;

import 'dart:async';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

/// Convenience used by this module: `exec` runs a script without parameters.
extension SqlExec on Database {
  void exec(String sql) => execute(sql);
}

/// Table names, in one place so SQL strings and repositories cannot drift.
class Tables {
  const Tables._();

  static const String meta = 'meta';
  static const String households = 'households';
  static const String categories = 'categories';
  static const String ledger = 'ledger';
  static const String billTemplates = 'bill_templates';
  static const String bills = 'bills';
  static const String budgets = 'budgets';
  static const String goals = 'goals';
  static const String comments = 'comments';
  static const String notifications = 'notifications';
  static const String outbox = 'outbox';
  static const String pairingCodes = 'pairing_codes';
  static const String pendingUndo = 'pending_undo';
  static const String devices = 'devices';
  static const String syncState = 'sync_state';
  static const String householdsMembers = 'household_members';
}

/// Versioned local schema. `schemaVersion` is bumped only together with
/// [_migrationSteps].
class AppDatabase {
  AppDatabase._(this.db);

  final Database db;
  final StreamController<void> _changes = StreamController<void>.broadcast();
  int _userVersion = 0;

  static const int schemaVersion = 4;

  static Future<AppDatabase> open({String? filePath}) async {
    final path = filePath ?? await _defaultPath();
    final db = sqlite3.open(path);
    db.exec('PRAGMA foreign_keys = ON;');
    db.exec('PRAGMA journal_mode = WAL;');
    db.exec('PRAGMA synchronous = NORMAL;');
    final database = AppDatabase._(db);
    database._userVersion = database._readUserVersion();
    database._migrate();
    return database;
  }

  static Future<String> _defaultPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}/baytna.db';
  }

  static String inMemoryPath() => ':memory:';

  int _readUserVersion() {
    final rows = query('PRAGMA user_version;');
    return rows.isEmpty ? 0 : (rows.first.values.first as int);
  }

  /// Runs a statement with optional parameters (no result set).
  void run(String sql, [List<Object?> params = const []]) {
    if (params.isEmpty) {
      db.execute(sql);
    } else {
      db.execute(sql, params);
    }
  }

  /// First row of a query, or `null` when there is none.
  Map<String, Object?>? queryOne(String sql, [List<Object?> params = const []]) {
    final rows = query(sql, params);
    return rows.isEmpty ? null : rows.first;
  }

  int get version => _userVersion;

  /// Runs pending migrations inside a transaction. A failed migration rolls
  /// everything back so the previous database stays usable.
  void _migrate() {
    if (_userVersion >= schemaVersion) return;
    db.exec('BEGIN IMMEDIATE;');
    try {
      for (var version = _userVersion + 1; version <= schemaVersion; version++) {
        switch (version) {
          case 1:
            db.exec(_schemaV1);
            break;
          case 2:
            db.exec(_schemaV2);
            break;
          case 3:
            db.exec(_schemaV3);
            break;
          case 4:
            db.exec(_schemaV4);
            break;
          default:
            break;
        }
        db.exec('PRAGMA user_version = $version;');
      }
      db.exec('COMMIT;');
    } catch (_) {
      db.exec('ROLLBACK;');
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Query helpers
  // ---------------------------------------------------------------------------

  List<Map<String, Object?>> query(String sql, [List<Object?> params = const []]) {
    final statement = db.prepare(sql);
    try {
      if (params.isNotEmpty) statement.bind(params);
      final rows = <Map<String, Object?>>[];
      while (statement.step()) {
        final row = <String, Object?>{};
        for (var i = 0; i < statement.columnCount; i++) {
          row[statement.columnName(i)] = statement.columnValue(i);
        }
        rows.add(row);
      }
      return rows;
    } finally {
      statement.dispose();
    }
  }

  /// Runs a SELECT that returns at most one row.
  Map<String, Object?>? _queryOne(String sql, [List<Object?> params = const []]) {
    final rows = query(sql, params);
    return rows.isEmpty ? null : rows.first;
  }

  void _exec(String sql, [List<Object?> params = const []]) {
    if (params.isEmpty) {
      db.exec(sql);
      return;
    }
    final statement = db.prepare(sql);
    try {
      statement.bind(params);
      statement.step();
    } finally {
      statement.dispose();
    }
    _changed();
  }

  void _execMany(String sql) {
    db.exec(sql);
    _changed();
  }

  /// Runs [body] inside one SQLite transaction.
  void transaction(void Function() body) {
    db.exec('BEGIN IMMEDIATE;');
    try {
      body();
      db.exec('COMMIT;');
    } catch (_) {
      db.exec('ROLLBACK;');
      rethrow;
    }
    _changed();
  }

  void _changed() {
    if (!_changes.isClosed) _changes.add(null);
  }

  /// Emits whenever any table changes; repositories expose typed wrappers.
  Stream<void> get changes => _changes.stream;

  /// Live query stream: re-runs [sql] every time the database changes.
  Stream<List<Map<String, Object?>>> watchQuery(
    String sql, [
    List<Object?> params = const [],
  ]) {
    final controller = StreamController<List<Map<String, Object?>>>.broadcast();
    StreamSubscription<void>? subscription;
    var disposed = false;

    Future<void> refresh() async {
      if (disposed) return;
      try {
        final rows = query(sql, params);
        if (!disposed && !controller.isClosed) controller.add(rows);
      } on Object catch (_) {
        // A query must never crash the UI; the next change retries.
      }
    }

    subscription = _changes.stream.listen((_) => refresh());
    controller.onCancel = () {
      disposed = true;
      subscription?.cancel();
    };
    refresh();
    return controller.stream;
  }

  /// Convenience wrapper returning typed rows.
  Stream<List<T>> watch<T>(
    String Function() sqlBuilder, [
    T Function(Map<String, Object?> row)? mapper,
  ]) {
    return watchQuery(sqlBuilder()).map<List<T>>((rows) =>
        rows.map((row) => mapper == null ? (row as T) : mapper(row)).toList());
  }

  /// Returns `true` when [sql] (a single statement) executed without error.
  bool tryExec(String sql) {
    try {
      db.exec(sql);
      return true;
    } on Object {
      return false;
    }
  }

  /// Full-text-ish search over ledger notes and categories.
  List<Map<String, Object?>> searchLedger(String householdId, String searchTerm) {
    final term = searchTerm.trim();
    if (term.isEmpty) return [];
    final pattern = '%${term.replaceAll('%', r'\%').replaceAll('_', r'\_')}%';
    return query(
      "SELECT * FROM ledger WHERE household_id = ? AND "
      "(note LIKE ? ESCAPE '\\' OR category_id IN "
      "(SELECT id FROM categories WHERE household_id = ? AND name LIKE ? ESCAPE '\\')) "
      "ORDER BY occurred_at_ms DESC",
      [householdId, pattern, householdId, pattern],
    );
  }

  void close() {
    db.close();
    _changes.close();
  }
}

const String _schemaV1 = '''
CREATE TABLE IF NOT EXISTS meta (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at_ms INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS households (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  owner_id TEXT NOT NULL,
  created_at_ms INTEGER NOT NULL,
  member_count INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS household_members (
  household_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  joined_at_ms INTEGER NOT NULL,
  role TEXT NOT NULL DEFAULT 'member',
  PRIMARY KEY (household_id, user_id)
);

CREATE TABLE IF NOT EXISTS categories (
  id TEXT PRIMARY KEY,
  household_id TEXT NOT NULL,
  name TEXT NOT NULL,
  icon_key TEXT NOT NULL,
  color_key TEXT NOT NULL DEFAULT 'terracotta',
  kind TEXT NOT NULL DEFAULT 'expense',
  archived INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS ledger (
  id TEXT PRIMARY KEY,
  household_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  type TEXT NOT NULL,
  amount_minor INTEGER NOT NULL,
  category_id TEXT,
  note TEXT,
  payment_source TEXT NOT NULL DEFAULT 'house',
  occurred_at_ms INTEGER NOT NULL,
  created_at_device_ms INTEGER NOT NULL,
  tz_offset_minutes INTEGER NOT NULL,
  server_received_at_ms INTEGER,
  reversal_of TEXT,
  replaces_entry_id TEXT,
  bill_id TEXT,
  goal_id TEXT,
  settles_for_user_id TEXT,
  exceptional INTEGER NOT NULL DEFAULT 0,
  important INTEGER NOT NULL DEFAULT 0,
  status TEXT NOT NULL DEFAULT 'pending',
  attachment_path TEXT
);
CREATE INDEX IF NOT EXISTS ledger_household_time ON ledger(household_id, occurred_at_ms);
CREATE INDEX IF NOT EXISTS ledger_reversal ON ledger(reversal_of);

CREATE TABLE IF NOT EXISTS bill_templates (
  id TEXT PRIMARY KEY,
  household_id TEXT NOT NULL,
  name TEXT NOT NULL,
  icon_key TEXT NOT NULL DEFAULT 'doc',
  category_id TEXT,
  due_mode TEXT NOT NULL DEFAULT 'day_of_month',
  due_day INTEGER NOT NULL DEFAULT 1,
  remind_days_before INTEGER NOT NULL DEFAULT 3,
  estimate_mode TEXT NOT NULL DEFAULT 'average3',
  estimate_minor INTEGER,
  default_source TEXT NOT NULL DEFAULT 'house',
  version INTEGER NOT NULL DEFAULT 1,
  archived INTEGER NOT NULL DEFAULT 0,
  updated_at_ms INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS bills (
  id TEXT PRIMARY KEY,
  household_id TEXT NOT NULL,
  template_id TEXT NOT NULL,
  period TEXT NOT NULL,
  amount_minor INTEGER NOT NULL,
  due_day INTEGER NOT NULL,
  due_at_ms INTEGER NOT NULL,
  status TEXT NOT NULL DEFAULT 'pending',
  paid_entry_id TEXT,
  duplicate_flag INTEGER NOT NULL DEFAULT 0,
  duplicate_of TEXT,
  version INTEGER NOT NULL DEFAULT 1,
  created_at_ms INTEGER NOT NULL
);
CREATE UNIQUE INDEX IF NOT EXISTS bills_template_period
  ON bills(template_id, period);

CREATE TABLE IF NOT EXISTS budgets (
  household_id TEXT NOT NULL,
  scope TEXT NOT NULL,
  category_id TEXT,
  limit_minor INTEGER NOT NULL,
  version INTEGER NOT NULL DEFAULT 1,
  updated_at_ms INTEGER NOT NULL DEFAULT 0,
  PRIMARY KEY (household_id, scope, category_id)
);

CREATE TABLE IF NOT EXISTS goals (
  id TEXT PRIMARY KEY,
  household_id TEXT NOT NULL,
  name TEXT NOT NULL,
  target_minor INTEGER NOT NULL,
  current_minor INTEGER NOT NULL DEFAULT 0,
  version INTEGER NOT NULL DEFAULT 1,
  archived INTEGER NOT NULL DEFAULT 0
);

CREATE TABLE IF NOT EXISTS comments (
  id TEXT PRIMARY KEY,
  entry_id TEXT NOT NULL,
  author_id TEXT NOT NULL,
  body TEXT NOT NULL,
  created_at_ms INTEGER NOT NULL,
  server_received_at_ms INTEGER
);
CREATE INDEX IF NOT EXISTS comments_entry ON comments(entry_id);

CREATE TABLE IF NOT EXISTS notifications (
  id TEXT PRIMARY KEY,
  household_id TEXT NOT NULL,
  recipient_id TEXT NOT NULL,
  kind TEXT NOT NULL,
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  entry_id TEXT,
  created_at_ms INTEGER NOT NULL DEFAULT 0,
  read_at_ms INTEGER,
  fired_at_ms INTEGER,
  delivered_at_ms INTEGER
);
CREATE INDEX IF NOT EXISTS notifications_recipient ON notifications(recipient_id, read_at_ms);

CREATE TABLE IF NOT EXISTS outbox (
  id TEXT PRIMARY KEY,
  op TEXT NOT NULL,
  payload TEXT NOT NULL,
  created_at_ms INTEGER NOT NULL,
  attempts INTEGER NOT NULL DEFAULT 0,
  next_attempt_at_ms INTEGER NOT NULL DEFAULT 0,
  state TEXT NOT NULL DEFAULT 'pending',
  last_error TEXT
);
CREATE INDEX IF NOT EXISTS outbox_order ON outbox(state, created_at_ms);

CREATE TABLE IF NOT EXISTS pairing_codes (
  household_id TEXT PRIMARY KEY,
  code_hash TEXT NOT NULL,
  expires_at_ms INTEGER NOT NULL,
  created_at_ms INTEGER NOT NULL,
  used_at_ms INTEGER,
  attempts INTEGER NOT NULL DEFAULT 0,
  locked_until_ms INTEGER,
  version INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE IF NOT EXISTS pending_undo (
  id TEXT PRIMARY KEY,
  entry_id TEXT NOT NULL,
  payload TEXT NOT NULL,
  created_at_ms INTEGER NOT NULL,
  expires_at_ms INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS devices (
  id TEXT PRIMARY KEY,
  household_id TEXT NOT NULL,
  user_id TEXT NOT NULL,
  platform TEXT NOT NULL,
  fcm_token TEXT,
  last_seen_ms INTEGER NOT NULL DEFAULT 0,
  revoked_at_ms INTEGER
);
CREATE INDEX IF NOT EXISTS devices_household ON devices(household_id, user_id);

CREATE TABLE IF NOT EXISTS sync_state (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL,
  updated_at_ms INTEGER NOT NULL
);
''';

const String _schemaV2 = '''
ALTER TABLE ledger ADD COLUMN clock_skew INTEGER NOT NULL DEFAULT 0;
ALTER TABLE ledger ADD COLUMN splits TEXT;
ALTER TABLE ledger ADD COLUMN image_hash TEXT;
ALTER TABLE notifications ADD COLUMN silent INTEGER NOT NULL DEFAULT 0;
''';

const String _schemaV3 = '''
ALTER TABLE bills ADD COLUMN duplicate_of TEXT;
ALTER TABLE goals ADD COLUMN icon_key TEXT NOT NULL DEFAULT 'jar';
CREATE INDEX IF NOT EXISTS bills_status ON bills(status, due_at_ms);
''';

const String _schemaV4 = '''
ALTER TABLE notifications ADD COLUMN scheduled_for_ms INTEGER NOT NULL DEFAULT 0;
''';
