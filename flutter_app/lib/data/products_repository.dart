import "../domain/barcode.dart";
import "../domain/models.dart";
import "../domain/pricing.dart";
import "app_database.dart";
import "mappers.dart";

class ProductsRepository {
  const ProductsRepository();

  Future<List<Product>> list(SqlExecutor db, {String search = "", Category? category}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (category != null) {
      where.add("category = ?");
      args.add(category.name);
    }
    final query = search.trim();
    if (query.isNotEmpty) {
      where.add("(LOWER(name) LIKE ? OR LOWER(sku) LIKE ? OR barcode LIKE ?)");
      final like = "%${query.toLowerCase()}%";
      args
        ..add(like)
        ..add(like)
        ..add("%$query%");
    }
    final rows = await db.query(
      "SELECT * FROM products ${where.isEmpty ? "" : "WHERE ${where.join(" AND ")}"} "
      "ORDER BY name COLLATE NOCASE",
      args,
    );
    return rows.map(mapProduct).toList();
  }

  Future<Product?> byId(SqlExecutor db, String id) async {
    final rows = await db.query("SELECT * FROM products WHERE id = ?", [id]);
    return rows.isEmpty ? null : mapProduct(rows.first);
  }

  /// Поиск по штрихкоду — основа сканирования в приходе и отгрузке.
  Future<Product?> byBarcode(SqlExecutor db, String barcode) async {
    final candidates = barcodeCandidates(barcode);
    if (candidates.isEmpty) return null;
    final placeholders = List.filled(candidates.length, "?").join(", ");
    final rows = await db.query(
      "SELECT * FROM products WHERE barcode IN ($placeholders) LIMIT 1",
      candidates,
    );
    if (rows.isNotEmpty) return mapProduct(rows.first);

    // Резерв: в базе мог остаться код, сохранённый до нормализации.
    final all = await db.query("SELECT * FROM products WHERE barcode <> ''");
    final normalized = candidates.map(normalizeBarcode).toSet();
    for (final row in all) {
      if (normalized.contains(normalizeBarcode(row["barcode"]?.toString() ?? ""))) {
        return mapProduct(row);
      }
    }
    return null;
  }

  Future<Product?> bySku(SqlExecutor db, String sku) async {
    final rows = await db.query("SELECT * FROM products WHERE LOWER(sku) = LOWER(?) LIMIT 1", [sku]);
    return rows.isEmpty ? null : mapProduct(rows.first);
  }

  /// Штрихкод или SKU — то, что оператор может ввести руками.
  Future<Product?> byCode(SqlExecutor db, String code) async {
    return await byBarcode(db, code) ?? await bySku(db, code);
  }

  Future<void> insert(SqlExecutor db, Product product) async {
    final row = productToRow(product);
    await db.run(
      "INSERT INTO products (${row.keys.join(", ")}) VALUES (${row.keys.map((_) => "?").join(", ")})",
      row.values.toList(),
    );
  }

  Future<void> update(SqlExecutor db, Product product) async {
    await db.run(
      """UPDATE products SET
         name = ?, category = ?, sku = ?, barcode = ?, description = ?, image_path = ?,
         source_price = ?, fx_rate_to_uzs = ?, weight_kg = ?, logistics_rate_per_kg = ?,
         markup_multiplier = ?, extra_cost_per_unit = ?, unit_cost = ?, sale_price = ?,
         stock_qty = ?, reserved_qty = ?, updated_at = ?
       WHERE id = ?""",
      [
        product.name,
        product.category.name,
        product.sku,
        product.barcode,
        product.description,
        product.imagePath,
        product.sourcePrice,
        product.fxRateToUzs,
        product.weightKg,
        product.logisticsRatePerKg,
        product.markupMultiplier,
        product.extraCostPerUnit,
        product.unitCost,
        product.salePrice,
        product.stockQty,
        product.reservedQty,
        product.updatedAt,
        product.id,
      ],
    );
  }

  /// Фото товара: сохраняем путь к локальному файлу (пустая строка — удалить фото).
  Future<void> updateImage(SqlExecutor db, String productId, String imagePath) async {
    await db.run("UPDATE products SET image_path = ?, updated_at = ? WHERE id = ?", [
      imagePath,
      todayIso(),
      productId,
    ]);
  }

  /// Привязка штрихкода к существующему товару (когда сканер не нашёл код).
  Future<void> bindBarcode(SqlExecutor db, String productId, String barcode) async {
    await db.run("UPDATE products SET barcode = ?, updated_at = ? WHERE id = ?", [
      normalizeBarcode(barcode),
      todayIso(),
      productId,
    ]);
  }

  Future<void> delete(SqlExecutor db, String id) async {
    await db.run("DELETE FROM products WHERE id = ?", [id]);
  }

  /// Резервирование при продаже: reserved_qty += qty.
  Future<void> reserve(SqlExecutor db, String productId, num qty) async {
    await db.run("UPDATE products SET reserved_qty = reserved_qty + ?, updated_at = ? WHERE id = ?", [
      qty,
      todayIso(),
      productId,
    ]);
  }

  Future<void> release(SqlExecutor db, String productId, num qty) async {
    await db.run(
      "UPDATE products SET reserved_qty = MAX(0, reserved_qty - ?), updated_at = ? WHERE id = ?",
      [qty, todayIso(), productId],
    );
  }

  /// Отгрузка: списание остатка и снятие резерва.
  Future<void> ship(SqlExecutor db, String productId, num qty) async {
    await db.run(
      "UPDATE products SET stock_qty = MAX(0, stock_qty - ?), "
      "reserved_qty = MAX(0, reserved_qty - ?), updated_at = ? WHERE id = ?",
      [qty, qty, todayIso(), productId],
    );
  }

  Future<StockSummary> summary(SqlExecutor db) async {
    final rows = await db.query("""
      SELECT
        COUNT(*) AS product_count,
        COALESCE(SUM(stock_qty), 0) AS stock_qty,
        COALESCE(SUM(reserved_qty), 0) AS reserved_qty,
        COALESCE(SUM(stock_qty * unit_cost), 0) AS stock_value,
        COALESCE(SUM(stock_qty * sale_price), 0) AS retail_value
      FROM products
    """);
    final row = rows.isEmpty ? const <String, Object?>{} : rows.first;
    int asInt(String key) => toNumber(row[key]).round();
    return StockSummary(
      productCount: asInt("product_count"),
      stockQty: toNumber(row["stock_qty"]),
      reservedQty: toNumber(row["reserved_qty"]),
      stockValue: toNumber(row["stock_value"]),
      retailValue: toNumber(row["retail_value"]),
    );
  }
}
