import "package:path/path.dart" as p;
import "package:sqflite/sqflite.dart";

const String databaseName = "victoria_inventory.db";
const int latestSchemaVersion = 2;

const List<String> _v1Statements = [
  """
  CREATE TABLE IF NOT EXISTS products (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    category TEXT NOT NULL CHECK (category IN ('skincare','perfume','pajamas')),
    sku TEXT NOT NULL UNIQUE,
    barcode TEXT NOT NULL DEFAULT '',
    description TEXT NOT NULL DEFAULT '',
    image_path TEXT NOT NULL DEFAULT '',
    source_price REAL NOT NULL DEFAULT 0,
    fx_rate_to_uzs REAL NOT NULL DEFAULT 0,
    weight_kg REAL NOT NULL DEFAULT 0,
    logistics_rate_per_kg REAL NOT NULL DEFAULT 0,
    markup_multiplier REAL NOT NULL DEFAULT 3,
    extra_cost_per_unit REAL NOT NULL DEFAULT 0,
    unit_cost REAL NOT NULL DEFAULT 0,
    sale_price REAL NOT NULL DEFAULT 0,
    stock_qty REAL NOT NULL DEFAULT 0,
    reserved_qty REAL NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL
  )
  """,
  """
  CREATE UNIQUE INDEX IF NOT EXISTS idx_products_barcode
  ON products (barcode) WHERE barcode <> ''
  """,
  "CREATE INDEX IF NOT EXISTS idx_products_category ON products (category)",
  "CREATE INDEX IF NOT EXISTS idx_products_name ON products (name)",
  """
  CREATE TABLE IF NOT EXISTS orders (
    id TEXT PRIMARY KEY,
    number TEXT NOT NULL UNIQUE,
    supplier TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL DEFAULT 'draft'
      CHECK (status IN ('draft','sent','confirmed','received')),
    note TEXT NOT NULL DEFAULT '',
    currency TEXT NOT NULL DEFAULT 'USD',
    fx_rate_to_uzs REAL NOT NULL DEFAULT 0,
    logistics_rate_per_kg REAL NOT NULL DEFAULT 0,
    markup_multiplier REAL NOT NULL DEFAULT 3,
    round_step_uzs REAL NOT NULL DEFAULT 1000,
    total_qty REAL NOT NULL DEFAULT 0,
    total_cost REAL NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    confirmed_at TEXT,
    received_at TEXT
  )
  """,
  "CREATE INDEX IF NOT EXISTS idx_orders_status ON orders (status)",
  """
  CREATE TABLE IF NOT EXISTS order_lines (
    id TEXT PRIMARY KEY,
    order_id TEXT NOT NULL REFERENCES orders (id) ON DELETE CASCADE,
    product_id TEXT,
    product_name TEXT NOT NULL,
    category TEXT NOT NULL DEFAULT 'perfume',
    barcode TEXT NOT NULL DEFAULT '',
    sku TEXT NOT NULL DEFAULT '',
    ordered_qty REAL NOT NULL DEFAULT 0,
    received_qty REAL NOT NULL DEFAULT 0,
    source_price REAL NOT NULL DEFAULT 0,
    weight_kg REAL NOT NULL DEFAULT 0,
    unit_cost REAL NOT NULL DEFAULT 0,
    sale_price REAL NOT NULL DEFAULT 0,
    line_cost_total REAL NOT NULL DEFAULT 0
  )
  """,
  "CREATE INDEX IF NOT EXISTS idx_order_lines_order ON order_lines (order_id)",
  """
  CREATE TABLE IF NOT EXISTS operations (
    id TEXT PRIMARY KEY,
    number TEXT NOT NULL UNIQUE,
    kind TEXT NOT NULL CHECK (kind IN ('receipt','sale','pick','shipment')),
    status TEXT NOT NULL DEFAULT 'draft'
      CHECK (status IN ('draft','in_progress','ready','done','cancelled')),
    order_id TEXT,
    parent_id TEXT,
    partner TEXT NOT NULL DEFAULT '',
    note TEXT NOT NULL DEFAULT '',
    total_qty REAL NOT NULL DEFAULT 0,
    total_amount REAL NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL,
    updated_at TEXT NOT NULL,
    completed_at TEXT
  )
  """,
  "CREATE INDEX IF NOT EXISTS idx_operations_kind ON operations (kind, status)",
  "CREATE INDEX IF NOT EXISTS idx_operations_order ON operations (order_id)",
  """
  CREATE TABLE IF NOT EXISTS operation_lines (
    id TEXT PRIMARY KEY,
    operation_id TEXT NOT NULL REFERENCES operations (id) ON DELETE CASCADE,
    product_id TEXT NOT NULL,
    product_name TEXT NOT NULL,
    barcode TEXT NOT NULL DEFAULT '',
    qty REAL NOT NULL DEFAULT 0,
    picked_qty REAL NOT NULL DEFAULT 0,
    unit_cost REAL NOT NULL DEFAULT 0,
    sale_price REAL NOT NULL DEFAULT 0,
    line_total REAL NOT NULL DEFAULT 0
  )
  """,
  """
  CREATE INDEX IF NOT EXISTS idx_operation_lines_operation
  ON operation_lines (operation_id)
  """,
  """
  CREATE TABLE IF NOT EXISTS settings (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
  )
  """,
  """
  CREATE TABLE IF NOT EXISTS schema_migrations (
    version INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    applied_at TEXT NOT NULL
  )
  """,
];

/// Общий интерфейс запросов: работает и для базы, и для транзакции.
abstract class SqlExecutor {
  Future<List<Map<String, Object?>>> query(String sql, [List<Object?>? args]);

  Future<void> run(String sql, [List<Object?>? args]);
}

class _Executor implements SqlExecutor {
  _Executor(this._db);

  final DatabaseExecutor _db;

  @override
  Future<List<Map<String, Object?>>> query(String sql, [List<Object?>? args]) =>
      _db.rawQuery(sql, args);

  @override
  Future<void> run(String sql, [List<Object?>? args]) => _db.execute(sql, args);
}

/// Локальная SQLite-база. Все данные живут на устройстве, сервера нет.
class AppDatabase implements SqlExecutor {
  AppDatabase({DatabaseFactory? factory, String? path})
    : _factory = factory ?? databaseFactory,
      _customPath = path;

  final DatabaseFactory _factory;
  final String? _customPath;

  Database? _db;

  Database get _database {
    final db = _db;
    if (db == null) throw StateError("База не открыта. Вызовите open().");
    return db;
  }

  bool get isOpen => _db != null;

  String get path => _customPath ?? "";

  Future<void> open() async {
    if (_db != null) return;
    final dbPath = _customPath ?? p.join(await _factory.getDatabasesPath(), databaseName);
    _db = await _factory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: latestSchemaVersion,
        onConfigure: (db) => db.execute("PRAGMA foreign_keys = ON"),
        onCreate: (db, version) async {
          for (final statement in _v1Statements) {
            await db.execute(statement);
          }
          await db.insert("schema_migrations", {
            "version": version,
            "name": "initial_schema",
            "applied_at": DateTime.now().toUtc().toIso8601String(),
          });
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          // v2: фото товара (локальный путь к файлу изображения).
          if (oldVersion < 2) {
            await db.execute("ALTER TABLE products ADD COLUMN image_path TEXT NOT NULL DEFAULT ''");
            await db.insert("schema_migrations", {
              "version": 2,
              "name": "product_image",
              "applied_at": DateTime.now().toUtc().toIso8601String(),
            });
          }
        },
      ),
    );
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  /// Папка рядом с базой: сюда пишутся JSON-копии, чтобы не тянуть лишние плагины.
  Future<String> databasesPath() async {
    final custom = _customPath;
    if (custom != null) return p.dirname(custom);
    return _factory.getDatabasesPath();
  }

  @override
  Future<List<Map<String, Object?>>> query(String sql, [List<Object?>? args]) =>
      _database.rawQuery(sql, args);

  @override
  Future<void> run(String sql, [List<Object?>? args]) => _database.execute(sql, args);

  /// Все операции одного бизнес-процесса выполняются в одной транзакции:
  /// при ошибке база остаётся в прежнем состоянии.
  Future<T> transaction<T>(Future<T> Function(SqlExecutor tx) action) {
    return _database.transaction((txn) => action(_Executor(txn)));
  }
}
