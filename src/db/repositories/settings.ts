import type { AppSettings } from "../../domain/types";
import type { SqlDriver } from "../driver";
import { mapSettings } from "../mappers";

export async function loadSettings(db: SqlDriver): Promise<AppSettings> {
  const rows = await db.query("SELECT key, value FROM settings");
  const settings = mapSettings(rows);
  if (rows.length === 0) {
    await saveSettings(db, settings);
  }
  return settings;
}

export async function saveSettings(
  db: SqlDriver,
  patch: Partial<AppSettings>,
): Promise<AppSettings> {
  const entries = Object.entries(patch).filter(([, value]) => value !== undefined);
  if (entries.length) {
    await db.transaction(async (tx) => {
      for (const [key, value] of entries) {
        await tx.run(
          `INSERT INTO settings (key, value) VALUES (?, ?)
           ON CONFLICT (key) DO UPDATE SET value = excluded.value`,
          [key, JSON.stringify(value)],
        );
      }
    });
  }
  const rows = await db.query("SELECT key, value FROM settings");
  return mapSettings(rows);
}
