import { Capacitor } from "@capacitor/core";
import { DATABASE_NAME, LATEST_SCHEMA_VERSION } from "../db/schema";
import type { SqlDriver, SqlRow } from "../db/driver";

const TABLES = [
  "settings",
  "products",
  "orders",
  "order_lines",
  "operations",
  "operation_lines",
] as const;

type TableName = (typeof TABLES)[number];

export interface BackupPayload {
  app: "victoria-inventory";
  formatVersion: 1;
  exportedAt: string;
  database: string;
  schemaVersion: number;
  data: Record<TableName, SqlRow[]>;
}

export interface ImportSummary {
  products: number;
  orders: number;
  operations: number;
  importedAt: string;
}

function emptyData(): Record<TableName, SqlRow[]> {
  return {
    settings: [],
    products: [],
    orders: [],
    order_lines: [],
    operations: [],
    operation_lines: [],
  };
}

/** Полный дамп локальной SQLite-базы в JSON. */
export async function exportBackup(db: SqlDriver): Promise<BackupPayload> {
  const data = emptyData();
  for (const table of TABLES) {
    data[table] = await db.query(`SELECT * FROM ${table}`);
  }
  return {
    app: "victoria-inventory",
    formatVersion: 1,
    exportedAt: new Date().toISOString(),
    database: DATABASE_NAME,
    schemaVersion: LATEST_SCHEMA_VERSION,
    data,
  };
}

export function backupFileName(date = new Date()): string {
  const pad = (value: number) => String(value).padStart(2, "0");
  return `victoria-backup-${date.getFullYear()}${pad(date.getMonth() + 1)}${pad(date.getDate())}-${pad(date.getHours())}${pad(date.getMinutes())}.json`;
}

function validatePayload(raw: unknown): BackupPayload {
  if (!raw || typeof raw !== "object") throw new Error("Файл не похож на резервную копию");
  const payload = raw as Partial<BackupPayload>;
  if (payload.app !== "victoria-inventory") {
    throw new Error("Это не резервная копия Victoria’s Secret Inventory");
  }
  if (!payload.data || typeof payload.data !== "object") {
    throw new Error("В файле нет данных для импорта");
  }
  const data = emptyData();
  for (const table of TABLES) {
    const rows = (payload.data as Record<string, unknown>)[table];
    data[table] = Array.isArray(rows) ? (rows as SqlRow[]) : [];
  }
  return {
    app: "victoria-inventory",
    formatVersion: 1,
    exportedAt: String(payload.exportedAt ?? ""),
    database: String(payload.database ?? DATABASE_NAME),
    schemaVersion: Number(payload.schemaVersion ?? LATEST_SCHEMA_VERSION),
    data,
  };
}

export function parseBackupFile(content: string): BackupPayload {
  let parsed: unknown;
  try {
    parsed = JSON.parse(content);
  } catch {
    throw new Error("Не удалось разобрать JSON-файл");
  }
  return validatePayload(parsed);
}

/**
 * Импорт резервной копии: полностью заменяет локальную базу данными из файла.
 * Операция выполняется одной транзакцией — при ошибке база останется прежней.
 */
export async function importBackup(db: SqlDriver, content: string): Promise<ImportSummary> {
  const payload = parseBackupFile(content);
  if (payload.schemaVersion > LATEST_SCHEMA_VERSION) {
    throw new Error(
      `Копия создана в более новой версии приложения (схема ${payload.schemaVersion}). Обновите приложение.`,
    );
  }

  await db.transaction(async (tx) => {
    for (const table of [...TABLES].reverse()) {
      await tx.run(`DELETE FROM ${table}`);
    }
    for (const table of TABLES) {
      for (const row of payload.data[table]) {
        const columns = Object.keys(row).filter((column) => /^[a-z0-9_]+$/i.test(column));
        if (!columns.length) continue;
        const placeholders = columns.map(() => "?").join(", ");
        const values = columns.map((column) => row[column] ?? null);
        await tx.run(
          `INSERT INTO ${table} (${columns.join(", ")}) VALUES (${placeholders})`,
          values,
        );
      }
    }
  });

  return {
    products: payload.data.products.length,
    orders: payload.data.orders.length,
    operations: payload.data.operations.length,
    importedAt: new Date().toISOString(),
  };
}

/**
 * Сохранение копии на устройство:
 * Android — Documents + системный «Поделиться», браузер — скачивание файла.
 */
export async function saveBackupFile(payload: BackupPayload): Promise<string> {
  const json = JSON.stringify(payload, null, 2);
  const fileName = backupFileName();

  if (Capacitor.isNativePlatform()) {
    const { Filesystem, Directory, Encoding } = await import("@capacitor/filesystem");
    const { Share } = await import("@capacitor/share");
    const path = `victoria-backups/${fileName}`;
    const written = await Filesystem.writeFile({
      path,
      data: json,
      directory: Directory.Documents,
      encoding: Encoding.UTF8,
      recursive: true,
    });
    try {
      await Share.share({
        title: "Резервная копия Victoria’s Secret",
        text: `База товаров · ${new Date().toLocaleString("ru-RU")}`,
        url: written.uri,
        dialogTitle: "Сохранить или отправить базу",
      });
    } catch {
      /* пользователь закрыл шит — файл уже записан в Documents */
    }
    return `Documents/${path}`;
  }

  const blob = new Blob([json], { type: "application/json" });
  const url = URL.createObjectURL(blob);
  const link = document.createElement("a");
  link.href = url;
  link.download = fileName;
  document.body.appendChild(link);
  link.click();
  link.remove();
  setTimeout(() => URL.revokeObjectURL(url), 1000);
  return fileName;
}

export function readFileAsText(file: File): Promise<string> {
  return new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result ?? ""));
    reader.onerror = () => reject(reader.error ?? new Error("Не удалось прочитать файл"));
    reader.readAsText(file);
  });
}
