import type { Category, Product, StockSummary } from "../../domain/types";
import { weightedAverageCost } from "../../domain/pricing";
import { barcodeCandidates, normalizeBarcode } from "../../domain/barcode";
import type { SqlDriver } from "../driver";
import { mapProduct } from "../mappers";

export interface ProductFilter {
  search?: string;
  category?: Category | "all";
}

export async function listProducts(db: SqlDriver, filter: ProductFilter = {}): Promise<Product[]> {
  const where: string[] = [];
  const params: (string | number)[] = [];

  if (filter.category && filter.category !== "all") {
    where.push("category = ?");
    params.push(filter.category);
  }

  const search = filter.search?.trim();
  if (search) {
    where.push("(LOWER(name) LIKE ? OR LOWER(sku) LIKE ? OR barcode LIKE ?)");
    const like = `%${search.toLowerCase()}%`;
    params.push(like, like, `%${search}%`);
  }

  const rows = await db.query(
    `SELECT * FROM products ${where.length ? `WHERE ${where.join(" AND ")}` : ""}
     ORDER BY name COLLATE NOCASE`,
    params,
  );
  return rows.map(mapProduct);
}

export async function getProduct(db: SqlDriver, id: string): Promise<Product | null> {
  const rows = await db.query("SELECT * FROM products WHERE id = ?", [id]);
  return rows[0] ? mapProduct(rows[0]) : null;
}

/** Поиск товара по штрихкоду — основа сканирования в приходе и отгрузке. */
export async function findProductByBarcode(db: SqlDriver, barcode: string): Promise<Product | null> {
  const candidates = barcodeCandidates(barcode);
  if (candidates.length === 0) return null;
  const placeholders = candidates.map(() => "?").join(", ");
  const rows = await db.query(
    `SELECT * FROM products WHERE barcode IN (${placeholders}) LIMIT 1`,
    candidates,
  );
  if (rows[0]) return mapProduct(rows[0]);

  // Резерв: в базе мог остаться код, сохранённый до нормализации
  // (например, с пробелами или в другом формате EAN/UPC).
  const all = await db.query("SELECT * FROM products WHERE barcode <> ''");
  const normalized = new Set(candidates.map(normalizeBarcode));
  const legacy = all.find((row) => normalized.has(normalizeBarcode(String(row.barcode ?? ""))));
  return legacy ? mapProduct(legacy) : null;
}

export async function findProductBySku(db: SqlDriver, sku: string): Promise<Product | null> {
  const rows = await db.query("SELECT * FROM products WHERE LOWER(sku) = LOWER(?) LIMIT 1", [sku]);
  return rows[0] ? mapProduct(rows[0]) : null;
}

/** Штрихкод или SKU — то, что оператор может ввести руками. */
export async function findProductByCode(db: SqlDriver, code: string): Promise<Product | null> {
  return (await findProductByBarcode(db, code)) ?? (await findProductBySku(db, code));
}

export async function insertProduct(db: SqlDriver, product: Product): Promise<Product> {
  await db.run(
    `INSERT INTO products (
       id, name, category, sku, barcode, description,
       source_price, fx_rate_to_uzs, weight_kg, logistics_rate_per_kg,
       markup_multiplier, extra_cost_per_unit, unit_cost, sale_price,
       stock_qty, reserved_qty, created_at, updated_at
     ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    [
      product.id,
      product.name,
      product.category,
      product.sku,
      product.barcode,
      product.description,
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
      product.createdAt,
      product.updatedAt,
    ],
  );
  return product;
}

export async function updateProduct(db: SqlDriver, product: Product): Promise<Product> {
  await db.run(
    `UPDATE products SET
       name = ?, category = ?, sku = ?, barcode = ?, description = ?,
       source_price = ?, fx_rate_to_uzs = ?, weight_kg = ?, logistics_rate_per_kg = ?,
       markup_multiplier = ?, extra_cost_per_unit = ?, unit_cost = ?, sale_price = ?,
       stock_qty = ?, reserved_qty = ?, updated_at = ?
     WHERE id = ?`,
    [
      product.name,
      product.category,
      product.sku,
      product.barcode,
      product.description,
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
  return product;
}

/** Привязка штрихкода к существующему товару (когда сканер не нашёл код). */
export async function bindBarcode(
  db: SqlDriver,
  productId: string,
  barcode: string,
): Promise<void> {
  await db.run("UPDATE products SET barcode = ?, updated_at = ? WHERE id = ?", [
    normalizeBarcode(barcode),
    new Date().toISOString(),
    productId,
  ]);
}

export async function deleteProduct(db: SqlDriver, id: string): Promise<void> {
  await db.run("DELETE FROM products WHERE id = ?", [id]);
}

/**
 * Проведение прихода по позиции: пересчёт средневзвешенной себестоимости
 * и увеличение остатка. Вызывается только внутри транзакции операции.
 */
export async function receiveStock(
  db: SqlDriver,
  productId: string,
  qty: number,
  incomingUnitCost: number,
  salePrice: number,
): Promise<void> {
  const rows = await db.query(
    "SELECT stock_qty, unit_cost FROM products WHERE id = ?",
    [productId],
  );
  if (!rows[0]) throw new Error("Товар не найден на складе");
  const stockQty = Number(rows[0].stock_qty ?? 0);
  const unitCost = Number(rows[0].unit_cost ?? 0);
  const newQty = stockQty + qty;
  const newUnitCost = weightedAverageCost(stockQty, unitCost, qty, incomingUnitCost);
  await db.run(
    `UPDATE products
       SET stock_qty = ?, unit_cost = ?, sale_price = ?, updated_at = ?
     WHERE id = ?`,
    [newQty, newUnitCost, salePrice, new Date().toISOString(), productId],
  );
}

/** Резервирование при продаже: reserved_qty += qty. */
export async function reserveStock(db: SqlDriver, productId: string, qty: number): Promise<void> {
  await db.run(
    "UPDATE products SET reserved_qty = reserved_qty + ?, updated_at = ? WHERE id = ?",
    [qty, new Date().toISOString(), productId],
  );
}

export async function releaseStock(db: SqlDriver, productId: string, qty: number): Promise<void> {
  await db.run(
    `UPDATE products SET reserved_qty = MAX(0, reserved_qty - ?), updated_at = ?
     WHERE id = ?`,
    [qty, new Date().toISOString(), productId],
  );
}

/** Отгрузка: списание остатка и снятие резерва. */
export async function shipStock(db: SqlDriver, productId: string, qty: number): Promise<void> {
  await db.run(
    `UPDATE products
       SET stock_qty = MAX(0, stock_qty - ?),
           reserved_qty = MAX(0, reserved_qty - ?),
           updated_at = ?
     WHERE id = ?`,
    [qty, qty, new Date().toISOString(), productId],
  );
}

export async function getStockSummary(db: SqlDriver): Promise<StockSummary> {
  const rows = await db.query(
    `SELECT
       COUNT(*) AS product_count,
       COALESCE(SUM(stock_qty), 0) AS stock_qty,
       COALESCE(SUM(reserved_qty), 0) AS reserved_qty,
       COALESCE(SUM(stock_qty * unit_cost), 0) AS stock_value,
       COALESCE(SUM(stock_qty * sale_price), 0) AS retail_value
     FROM products`,
  );
  const row = rows[0] ?? {};
  return {
    productCount: Number(row.product_count ?? 0),
    stockQty: Number(row.stock_qty ?? 0),
    reservedQty: Number(row.reserved_qty ?? 0),
    stockValue: Number(row.stock_value ?? 0),
    retailValue: Number(row.retail_value ?? 0),
  };
}

/** Свободный остаток конкретного товара для проверки продажи. */
export async function getAvailableStock(db: SqlDriver, productId: string): Promise<number> {
  const rows = await db.query(
    "SELECT MAX(0, stock_qty - reserved_qty) AS available FROM products WHERE id = ?",
    [productId],
  );
  return Number(rows[0]?.available ?? 0);
}
