import "dart:convert";
import "dart:io";

import "package:file_picker/file_picker.dart";
import "package:path/path.dart" as p;
import "package:share_plus/share_plus.dart";

import "../data/app_database.dart";

const List<String> _tables = [
  "settings",
  "products",
  "orders",
  "order_lines",
  "operations",
  "operation_lines",
];

class BackupPayload {
  const BackupPayload({
    required this.exportedAt,
    required this.schemaVersion,
    required this.data,
  });

  final String exportedAt;
  final int schemaVersion;
  final Map<String, List<Map<String, Object?>>> data;

  Map<String, Object?> toJson() => {
    "app": "victoria-inventory",
    "formatVersion": 1,
    "exportedAt": exportedAt,
    "database": databaseName.replaceAll(".db", ""),
    "schemaVersion": schemaVersion,
    "data": data,
  };

  String encode() => const JsonEncoder.withIndent("  ").convert(toJson());
}

class ImportSummary {
  const ImportSummary({required this.products, required this.orders, required this.operations});

  final int products;
  final int orders;
  final int operations;
}

class BackupService {
  const BackupService(this._db);

  final AppDatabase _db;

  /// Полный дамп локальной SQLite-базы в JSON.
  Future<BackupPayload> export() async {
    final data = <String, List<Map<String, Object?>>>{};
    for (final table in _tables) {
      data[table] = await _db.query("SELECT * FROM $table");
    }
    return BackupPayload(
      exportedAt: DateTime.now().toUtc().toIso8601String(),
      schemaVersion: latestSchemaVersion,
      data: data,
    );
  }

  static String fileName([DateTime? date]) {
    final now = date ?? DateTime.now();
    String pad(int value) => value.toString().padLeft(2, "0");
    return "victoria-backup-${now.year}${pad(now.month)}${pad(now.day)}-"
        "${pad(now.hour)}${pad(now.minute)}.json";
  }

  /// Сохраняет копию в папку приложения и открывает системное «Поделиться».
  Future<String> saveAndShare(BackupPayload payload) async {
    final json = payload.encode();
    final base = await _db.databasesPath();
    final folder = Directory(p.join(base, "victoria-backups"));
    if (!await folder.exists()) await folder.create(recursive: true);
    final file = File(p.join(folder.path, fileName()));
    await file.writeAsString(json, flush: true);

    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: "application/json")],
          subject: "Резервная копия Victoria’s Secret",
          text: "База товаров · ${DateTime.now().toLocal()}",
        ),
      );
    } catch (_) {
      // пользователь закрыл лист «Поделиться» — файл уже записан
    }
    return file.path;
  }

  Future<String?> pickBackupText() async {
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    return utf8.decode(bytes, allowMalformed: true);
  }

  /// Импорт: полностью заменяет локальную базу данными из файла одной транзакцией.
  Future<ImportSummary> importFromText(String content) async {
    final payload = parse(content);
    await _db.transaction((tx) async {
      for (final table in _tables.reversed) {
        await tx.run("DELETE FROM $table");
      }
      for (final table in _tables) {
        for (final row in payload.data[table]!) {
          final columns = row.keys.where((column) => RegExp(r"^[a-z0-9_]+$", caseSensitive: false).hasMatch(column)).toList();
          if (columns.isEmpty) continue;
          final placeholders = List.filled(columns.length, "?").join(", ");
          final values = columns.map<Object?>((column) => row[column]).toList();
          await tx.run(
            "INSERT INTO $table (${columns.join(", ")}) VALUES ($placeholders)",
            values,
          );
        }
      }
    });

    return ImportSummary(
      products: payload.data["products"]!.length,
      orders: payload.data["orders"]!.length,
      operations: payload.data["operations"]!.length,
    );
  }

  BackupPayload parse(String content) {
    Object? decoded;
    try {
      decoded = jsonDecode(content);
    } catch (_) {
      throw Exception("Не удалось разобрать JSON-файл");
    }
    if (decoded is! Map<String, dynamic>) throw Exception("Файл не похож на резервную копию");
    if (decoded["app"] != "victoria-inventory") {
      throw Exception("Это не резервная копия Victoria’s Secret Inventory");
    }
    final rawData = decoded["data"];
    if (rawData is! Map) throw Exception("В файле нет данных для импорта");

    final data = <String, List<Map<String, Object?>>>{};
    for (final table in _tables) {
      final rows = rawData[table];
      data[table] = rows is List
          ? rows.whereType<Map>().map((row) => row.cast<String, Object?>()).toList()
          : <Map<String, Object?>>[];
    }

    final schemaVersion = int.tryParse(decoded["schemaVersion"]?.toString() ?? "") ?? latestSchemaVersion;
    if (schemaVersion > latestSchemaVersion) {
      throw Exception(
        "Копия создана в более новой версии приложения (схема $schemaVersion). Обновите приложение.",
      );
    }

    return BackupPayload(
      exportedAt: decoded["exportedAt"]?.toString() ?? "",
      schemaVersion: schemaVersion,
      data: data,
    );
  }
}
