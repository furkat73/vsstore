import "dart:io";

import "package:flutter_test/flutter_test.dart";
import "package:sqflite_common_ffi/sqflite_ffi.dart";
import "package:victoria_inventory/data/app_database.dart";
import "package:victoria_inventory/data/products_repository.dart";

void main() {
  late Directory tempDir;
  late AppDatabase database;

  setUpAll(() {
    sqfliteFfiInit();
  });

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp("vs_barcode_repository_");
    database = AppDatabase(
      factory: databaseFactoryFfi,
      path: "${tempDir.path}${Platform.pathSeparator}test.db",
    );
    await database.open();
  });

  tearDown(() async {
    await database.close();
    await tempDir.delete(recursive: true);
  });

  test("local lookup matches UPC-A and EAN-13 barcode variants", () async {
    await database.run(
      "INSERT INTO products (id, name, category, sku, barcode, created_at, updated_at) "
      "VALUES (?, ?, ?, ?, ?, ?, ?)",
      ["ean", "EAN product", "perfume", "SKU-EAN", "0800074212817", "today", "today"],
    );
    await database.run(
      "INSERT INTO products (id, name, category, sku, barcode, created_at, updated_at) "
      "VALUES (?, ?, ?, ?, ?, ?, ?)",
      ["upc", "UPC product", "perfume", "SKU-UPC", "800074212818", "today", "today"],
    );
    const repository = ProductsRepository();

    expect((await repository.byBarcode(database, "800074212817"))?.id, "ean");
    expect((await repository.byBarcode(database, "0800074212818"))?.id, "upc");
  });
}
