/**
 * Схема локальной SQLite-базы приложения.
 *
 * Все данные живут на устройстве: внешнего сервера и облачной БД нет.
 * На Android используется @capacitor-community/sqlite (нативный SQLite),
 * в браузере (превью и тесты) — тот же SQLite, скомпилированный в WASM (sql.js).
 *
 * Имена колонок в SQL — snake_case, в TypeScript-моделях — camelCase.
 * Преобразование делает слой репозиториев (src/db/mappers.ts).
 */

export const DATABASE_NAME = "victoria_inventory";

export interface Migration {
  version: number;
  name: string;
  statements: string[];
}

const V1_STATEMENTS: string[] = [
  `CREATE TABLE IF NOT EXISTS products (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    category TEXT NOT NULL CHECK (category IN ('skincare','perfume','pajamas')),
    sku TEXT NOT NULL UNIQUE,
    barcode TEXT NOT NULL DEFAULT '',
    description TEXT NOT NULL DEFAULT '',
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
  )`,
  `CREATE UNIQUE INDEX IF NOT EXISTS idx_products_barcode
     ON products (barcode) WHERE barcode <> ''`,
  `CREATE INDEX IF NOT EXISTS idx_products_category ON products (category)`,
  `CREATE INDEX IF NOT EXISTS idx_products_name ON products (name)`,

  `CREATE TABLE IF NOT EXISTS orders (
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
  )`,
  `CREATE INDEX IF NOT EXISTS idx_orders_status ON orders (status)`,

  `CREATE TABLE IF NOT EXISTS order_lines (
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
  )`,
  `CREATE INDEX IF NOT EXISTS idx_order_lines_order ON order_lines (order_id)`,

  `CREATE TABLE IF NOT EXISTS operations (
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
  )`,
  `CREATE INDEX IF NOT EXISTS idx_operations_kind ON operations (kind, status)`,
  `CREATE INDEX IF NOT EXISTS idx_operations_order ON operations (order_id)`,

  `CREATE TABLE IF NOT EXISTS operation_lines (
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
  )`,
  `CREATE INDEX IF NOT EXISTS idx_operation_lines_operation
     ON operation_lines (operation_id)`,

  `CREATE TABLE IF NOT EXISTS settings (
    key TEXT PRIMARY KEY,
    value TEXT NOT NULL
  )`,
];

export const MIGRATIONS: Migration[] = [
  { version: 1, name: "initial_schema", statements: V1_STATEMENTS },
];

export const LATEST_SCHEMA_VERSION = MIGRATIONS[MIGRATIONS.length - 1].version;

export const MIGRATIONS_TABLE_SQL = `CREATE TABLE IF NOT EXISTS schema_migrations (
  version INTEGER PRIMARY KEY,
  name TEXT NOT NULL,
  applied_at TEXT NOT NULL
)`;
