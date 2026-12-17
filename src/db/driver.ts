import { Capacitor } from "@capacitor/core";
import { DATABASE_NAME, LATEST_SCHEMA_VERSION, MIGRATIONS, MIGRATIONS_TABLE_SQL } from "./schema";

export type SqlValue = string | number | null;
export type SqlRow = Record<string, SqlValue>;

export interface RunResult {
  rowsAffected: number;
  lastId: number | null;
}

/**
 * Минимальный интерфейс SQLite-драйвера, под который написаны репозитории.
 * Реализации: нативный плагин Capacitor и WASM SQLite для браузера.
 */
export interface SqlDriver {
  readonly backend: "native" | "web";
  query<T = SqlRow>(sql: string, params?: SqlValue[]): Promise<T[]>;
  run(sql: string, params?: SqlValue[]): Promise<RunResult>;
  exec(sql: string): Promise<void>;
  transaction<T>(work: (tx: SqlDriver) => Promise<T>): Promise<T>;
  close(): Promise<void>;
}

/* ------------------------------------------------------------------ */
/* Web: sql.js (SQLite в WASM) + сохранение файла БД в IndexedDB       */
/* ------------------------------------------------------------------ */

const WEB_DB_KEY = "victoria_inventory.db";

async function readWebSnapshot(): Promise<Uint8Array | null> {
  try {
    const stored = await idbGet(WEB_DB_KEY);
    if (stored instanceof Uint8Array) return stored;
    if (stored instanceof ArrayBuffer) return new Uint8Array(stored);
    return null;
  } catch {
    return null;
  }
}

function idbOpen(): Promise<IDBDatabase> {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open("victoria-inventory", 1);
    request.onupgradeneeded = () => {
      if (!request.result.objectStoreNames.contains("files")) {
        request.result.createObjectStore("files");
      }
    };
    request.onsuccess = () => resolve(request.result);
    request.onerror = () => reject(request.error);
  });
}

async function idbGet(key: string): Promise<ArrayBuffer | Uint8Array | null> {
  if (typeof indexedDB === "undefined") return null;
  const db = await idbOpen();
  return new Promise((resolve, reject) => {
    const tx = db.transaction("files", "readonly");
    const request = tx.objectStore("files").get(key);
    request.onsuccess = () => resolve((request.result as ArrayBuffer | Uint8Array) ?? null);
    request.onerror = () => reject(request.error);
    tx.oncomplete = () => db.close();
  });
}

async function idbSet(key: string, value: Uint8Array): Promise<void> {
  if (typeof indexedDB === "undefined") return;
  const db = await idbOpen();
  return new Promise((resolve, reject) => {
    const tx = db.transaction("files", "readwrite");
    tx.objectStore("files").put(value, key);
    tx.oncomplete = () => {
      db.close();
      resolve();
    };
    tx.onerror = () => reject(tx.error);
  });
}

interface SqlJsStatement {
  bind(params: SqlValue[]): boolean;
  step(): boolean;
  getAsObject(): Record<string, SqlValue>;
  free(): boolean;
}

export interface SqlJsDatabase {
  exec(sql: string): unknown;
  prepare(sql: string): SqlJsStatement;
  run(sql: string, params?: SqlValue[]): void;
  export(): Uint8Array;
  close(): void;
}

type SqlJsStatic = {
  Database: new (data?: Uint8Array | null) => SqlJsDatabase;
};

async function createWebDriver(): Promise<SqlDriver> {
  const [{ default: initSqlJs }, wasmUrl] = await Promise.all([
    import("sql.js"),
    import("sql.js/dist/sql-wasm.wasm?url").then((module) => module.default as string),
  ]);

  const SQL = (await initSqlJs({
    locateFile: (file: string) => (file.endsWith(".wasm") ? wasmUrl : file),
  })) as unknown as SqlJsStatic;

  const snapshot = await readWebSnapshot();
  const db = snapshot ? new SQL.Database(snapshot) : new SQL.Database();

  let saveTimer: ReturnType<typeof setTimeout> | null = null;
  let closed = false;
  let transactionDepth = 0;

  const persistNow = () => {
    if (closed) return;
    try {
      void idbSet(WEB_DB_KEY, db.export());
    } catch {
      /* квота или приватный режим — продолжаем в памяти */
    }
  };

  const schedulePersist = () => {
    if (saveTimer) clearTimeout(saveTimer);
    saveTimer = setTimeout(persistNow, 120);
  };

  const driver: SqlDriver = {
    backend: "web",
    async query<T = SqlRow>(sql: string, params: SqlValue[] = []): Promise<T[]> {
      const statement = db.prepare(sql);
      try {
        if (params.length) statement.bind(params);
        const rows: T[] = [];
        while (statement.step()) {
          rows.push(statement.getAsObject() as T);
        }
        return rows;
      } finally {
        statement.free();
      }
    },
    async run(sql: string, params: SqlValue[] = []): Promise<RunResult> {
      db.run(sql, params);
      const changes = db.exec("SELECT changes() AS c, last_insert_rowid() AS id") as Array<{
        values?: unknown[][];
      }>;
      schedulePersist();
      const row = (changes[0]?.values?.[0] ?? [0, 0]) as [number, number];
      return { rowsAffected: Number(row[0] ?? 0), lastId: Number(row[1] ?? 0) };
    },
    async exec(sql: string): Promise<void> {
      db.exec(sql);
      schedulePersist();
    },
    async transaction<T>(work: (tx: SqlDriver) => Promise<T>): Promise<T> {
      // Вложенный вызов присоединяется к внешней транзакции.
      if (transactionDepth > 0) return work(driver);
      db.exec("BEGIN TRANSACTION");
      transactionDepth = 1;
      try {
        const result = await work(driver);
        db.exec("COMMIT");
        return result;
      } catch (error) {
        try {
          db.exec("ROLLBACK");
        } catch {
          /* ignore */
        }
        throw error;
      } finally {
        transactionDepth = 0;
        persistNow();
      }
    },
    async close(): Promise<void> {
      if (saveTimer) clearTimeout(saveTimer);
      persistNow();
      closed = true;
      db.close();
    },
  };

  return driver;
}

/* ------------------------------------------------------------------ */
/* Android / iOS: @capacitor-community/sqlite                          */
/* ------------------------------------------------------------------ */

interface NativeConnection {
  open(): Promise<void>;
  execute(statements: string): Promise<unknown>;
  query(statement: string, values?: SqlValue[]): Promise<{ values?: SqlRow[] }>;
  run(
    statement: string,
    values?: SqlValue[],
    transaction?: boolean,
    returnMode?: string,
  ): Promise<{ changes?: { changes?: number; lastId?: number } }>;
  beginTransaction(): Promise<void>;
  commitTransaction(): Promise<void>;
  rollbackTransaction(): Promise<void>;
  close(): Promise<void>;
}

async function createNativeDriver(): Promise<SqlDriver> {
  const { CapacitorSQLite, SQLiteConnection } = await import("@capacitor-community/sqlite");
  const sqlite = new SQLiteConnection(CapacitorSQLite);

  const existing = await sqlite.isConnection(DATABASE_NAME, false);
  const connection = existing.result
    ? await sqlite.retrieveConnection(DATABASE_NAME, false)
    : await sqlite.createConnection(DATABASE_NAME, false, "no-encryption", 1, false);

  const db = connection as unknown as NativeConnection;
  await db.open();

  let transactionDepth = 0;

  const driver: SqlDriver = {
    backend: "native",
    async query<T = SqlRow>(sql: string, params: SqlValue[] = []): Promise<T[]> {
      const result = await db.query(sql, params);
      return (result.values ?? []) as T[];
    },
    async run(sql: string, params: SqlValue[] = []): Promise<RunResult> {
      const result = await db.run(sql, params, false);
      return {
        rowsAffected: result.changes?.changes ?? 0,
        lastId: result.changes?.lastId ?? null,
      };
    },
    async exec(sql: string): Promise<void> {
      await db.execute(sql);
    },
    async transaction<T>(work: (tx: SqlDriver) => Promise<T>): Promise<T> {
      if (transactionDepth > 0) return work(driver);
      await db.beginTransaction();
      transactionDepth = 1;
      try {
        const result = await work(driver);
        await db.commitTransaction();
        return result;
      } catch (error) {
        await db.rollbackTransaction().catch(() => undefined);
        throw error;
      } finally {
        transactionDepth = 0;
      }
    },
    async close(): Promise<void> {
      await db.close();
    },
  };

  return driver;
}

/* ------------------------------------------------------------------ */
/* Открытие БД, миграции                                                */
/* ------------------------------------------------------------------ */

let driverPromise: Promise<SqlDriver> | null = null;

export function getBackendLabel(driver: SqlDriver): string {
  return driver.backend === "native" ? "SQLite (Android)" : "SQLite (WASM, превью)";
}

export async function openDatabase(): Promise<SqlDriver> {
  if (!driverPromise) {
    driverPromise = (async () => {
      const driver = Capacitor.isNativePlatform()
        ? await createNativeDriver()
        : await createWebDriver();
      await migrate(driver);
      return driver;
    })();
  }
  return driverPromise;
}

export async function migrate(driver: SqlDriver): Promise<void> {
  await driver.exec(MIGRATIONS_TABLE_SQL);
  const rows = await driver.query<{ version: number }>(
    "SELECT version FROM schema_migrations ORDER BY version",
  );
  const applied = new Set(rows.map((row) => Number(row.version)));

  for (const migration of MIGRATIONS) {
    if (applied.has(migration.version)) continue;
    await driver.transaction(async (tx) => {
      for (const statement of migration.statements) {
        await tx.exec(statement);
      }
      await tx.run("INSERT INTO schema_migrations (version, name, applied_at) VALUES (?, ?, ?)", [
        migration.version,
        migration.name,
        new Date().toISOString(),
      ]);
    });
  }

  const versionRow = await driver.query<{ version: number }>(
    "SELECT MAX(version) AS version FROM schema_migrations",
  );
  const current = Number(versionRow[0]?.version ?? 0);
  if (current !== LATEST_SCHEMA_VERSION) {
    throw new Error(
      `Схема БД устарела: ${current} вместо ${LATEST_SCHEMA_VERSION}. Перезапустите приложение.`,
    );
  }
}

/** Полный сброс локальной базы (используется кнопкой «Сбросить демо-данные»). */
export async function resetDatabase(): Promise<SqlDriver> {
  const driver = await openDatabase();
  await driver.transaction(async (tx) => {
    for (const table of ["operation_lines", "operations", "order_lines", "orders", "products", "settings"]) {
      await tx.run(`DELETE FROM ${table}`);
    }
  });
  return driver;
}

export async function closeDatabase(): Promise<void> {
  if (!driverPromise) return;
  const driver = await driverPromise;
  await driver.close();
  driverPromise = null;
}
