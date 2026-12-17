import path from "node:path";
import initSqlJs from "sql.js";
import type { SqlDriver, SqlRow, SqlValue } from "../../db/driver";
import { MIGRATIONS, MIGRATIONS_TABLE_SQL } from "../../db/schema";

/**
 * Тестовый драйвер на sql.js — тот же SQL, что и на Android,
 * но без нативного плагина Capacitor.
 */

interface NodeStatement {
  bind(params: SqlValue[]): boolean;
  step(): boolean;
  getAsObject(): SqlRow;
  free(): boolean;
}

export interface NodeDatabase {
  exec(sql: string): Array<{ values: unknown[][] }>;
  prepare(sql: string): NodeStatement;
  run(sql: string, params?: SqlValue[]): void;
  export(): Uint8Array;
  close(): void;
}

type SqlJsStatic = {
  Database: new (data?: Uint8Array | null) => NodeDatabase;
};

let sqlPromise: Promise<SqlJsStatic> | null = null;

export function loadSql(): Promise<SqlJsStatic> {
  if (!sqlPromise) {
    sqlPromise = initSqlJs({
      locateFile: (file: string) =>
        path.resolve(process.cwd(), "node_modules/sql.js/dist", file),
    }) as unknown as Promise<SqlJsStatic>;
  }
  return sqlPromise;
}

export function createDriver(db: NodeDatabase): SqlDriver {
  let depth = 0;
  const driver: SqlDriver = {
    backend: "web",
    async query<T = SqlRow>(sql: string, params: SqlValue[] = []): Promise<T[]> {
      const statement = db.prepare(sql);
      try {
        if (params.length) statement.bind(params);
        const rows: T[] = [];
        while (statement.step()) rows.push(statement.getAsObject() as T);
        return rows;
      } finally {
        statement.free();
      }
    },
    async run(sql: string, params: SqlValue[] = []) {
      db.run(sql, params);
      const result = db.exec("SELECT changes() AS c, last_insert_rowid() AS id");
      const row = (result[0]?.values?.[0] ?? [0, 0]) as [number, number];
      return { rowsAffected: Number(row[0]), lastId: Number(row[1]) };
    },
    async exec(sql: string) {
      db.exec(sql);
    },
    async transaction<T>(work: (tx: SqlDriver) => Promise<T>): Promise<T> {
      if (depth > 0) return work(driver);
      db.exec("BEGIN TRANSACTION");
      depth = 1;
      try {
        const result = await work(driver);
        db.exec("COMMIT");
        return result;
      } catch (error) {
        db.exec("ROLLBACK");
        throw error;
      } finally {
        depth = 0;
      }
    },
    async close() {
      db.close();
    },
  };
  return driver;
}

/** Чистая база со всеми миграциями. */
export async function freshDatabase(): Promise<{ db: NodeDatabase; driver: SqlDriver }> {
  const SQL = await loadSql();
  const db = new SQL.Database();
  db.exec(MIGRATIONS_TABLE_SQL);
  const driver = createDriver(db);
  for (const migration of MIGRATIONS) {
    for (const statement of migration.statements) await driver.exec(statement);
    await driver.run("INSERT INTO schema_migrations (version, name, applied_at) VALUES (?, ?, ?)", [
      migration.version,
      migration.name,
      new Date().toISOString(),
    ]);
  }
  return { db, driver };
}
