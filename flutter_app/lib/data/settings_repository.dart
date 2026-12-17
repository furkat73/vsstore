import "dart:convert";

import "../domain/models.dart";
import "../domain/pricing.dart";
import "app_database.dart";
import "mappers.dart";

class SettingsRepository {
  const SettingsRepository();

  Future<AppSettings> load(SqlExecutor db) async {
    final rows = await db.query("SELECT * FROM settings");
    return mapSettings(rows);
  }

  Future<void> save(SqlExecutor db, AppSettings settings) async {
    await set(db, "fxRateToUzs", settings.fxRateToUzs);
    await set(db, "logisticsRatePerKg", settings.logisticsRatePerKg);
    await set(db, "markupMultiplier", settings.markupMultiplier);
    await set(db, "extraCostPerUnit", settings.extraCostPerUnit);
    await set(db, "roundStepUzs", settings.roundStepUzs);
    await set(db, "companyName", settings.companyName);
    await set(db, "managerName", settings.managerName);
    await set(db, "warehouse", settings.warehouse);
    await set(db, "currency", settings.currency);
    await set(db, "nextOrderNumber", settings.nextOrderNumber);
    await set(db, "nextOperationNumber", settings.nextOperationNumber);
    if (settings.seededAt != null) await set(db, "seededAt", settings.seededAt!);
  }

  Future<void> set(SqlExecutor db, String key, Object value) async {
    await db.run(
      "INSERT INTO settings (key, value) VALUES (?, ?) "
      "ON CONFLICT (key) DO UPDATE SET value = excluded.value",
      [key, jsonEncode(value)],
    );
  }

  Future<double> readNumber(SqlExecutor db, String key, double fallback) async {
    final rows = await db.query("SELECT value FROM settings WHERE key = ?", [key]);
    if (rows.isEmpty) return fallback;
    try {
      return toNumber(jsonDecode(rows.first["value"].toString()));
    } catch (_) {
      return toNumber(rows.first["value"]);
    }
  }
}
