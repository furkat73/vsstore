import type { Order, OrderLine, OrderStatus, OrderWithLines } from "../../domain/types";
import type { SqlDriver } from "../driver";
import { mapOrder, mapOrderLine } from "../mappers";

export async function listOrders(db: SqlDriver, status?: OrderStatus): Promise<Order[]> {
  const rows = status
    ? await db.query("SELECT * FROM orders WHERE status = ? ORDER BY created_at DESC", [status])
    : await db.query("SELECT * FROM orders ORDER BY created_at DESC");
  return rows.map(mapOrder);
}

export async function getOrder(db: SqlDriver, id: string): Promise<OrderWithLines | null> {
  const orderRows = await db.query("SELECT * FROM orders WHERE id = ?", [id]);
  if (!orderRows[0]) return null;
  const lines = await listOrderLines(db, id);
  return { ...mapOrder(orderRows[0]), lines };
}

export async function listOrderLines(db: SqlDriver, orderId: string): Promise<OrderLine[]> {
  const rows = await db.query(
    "SELECT * FROM order_lines WHERE order_id = ? ORDER BY rowid",
    [orderId],
  );
  return rows.map(mapOrderLine);
}

export async function createOrder(
  db: SqlDriver,
  order: Order,
  lines: OrderLine[],
): Promise<OrderWithLines> {
  await db.run(
    `INSERT INTO orders (
       id, number, supplier, status, note, currency,
       fx_rate_to_uzs, logistics_rate_per_kg, markup_multiplier, round_step_uzs,
       total_qty, total_cost, created_at, updated_at, confirmed_at, received_at
     ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    [
      order.id,
      order.number,
      order.supplier,
      order.status,
      order.note,
      order.currency,
      order.fxRateToUzs,
      order.logisticsRatePerKg,
      order.markupMultiplier,
      order.roundStepUzs,
      order.totalQty,
      order.totalCost,
      order.createdAt,
      order.updatedAt,
      order.confirmedAt,
      order.receivedAt,
    ],
  );
  for (const line of lines) await insertOrderLine(db, line);
  await recalcOrderTotals(db, order.id);

  const saved = await getOrder(db, order.id);
  if (!saved) throw new Error("Не удалось создать заказ");
  return saved;
}

export async function updateOrderHeader(db: SqlDriver, order: Order): Promise<void> {
  await db.run(
    `UPDATE orders SET
       supplier = ?, note = ?, status = ?, fx_rate_to_uzs = ?,
       logistics_rate_per_kg = ?, markup_multiplier = ?, round_step_uzs = ?,
       updated_at = ?, confirmed_at = ?, received_at = ?
     WHERE id = ?`,
    [
      order.supplier,
      order.note,
      order.status,
      order.fxRateToUzs,
      order.logisticsRatePerKg,
      order.markupMultiplier,
      order.roundStepUzs,
      new Date().toISOString(),
      order.confirmedAt,
      order.receivedAt,
      order.id,
    ],
  );
}

export async function insertOrderLine(db: SqlDriver, line: OrderLine): Promise<void> {
  await db.run(
    `INSERT INTO order_lines (
       id, order_id, product_id, product_name, category, barcode, sku,
       ordered_qty, received_qty, source_price, weight_kg, unit_cost, sale_price, line_cost_total
     ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    [
      line.id,
      line.orderId,
      line.productId,
      line.productName,
      line.category,
      line.barcode,
      line.sku,
      line.orderedQty,
      line.receivedQty,
      line.sourcePrice,
      line.weightKg,
      line.unitCost,
      line.salePrice,
      line.lineCostTotal,
    ],
  );
}

export async function updateOrderLine(db: SqlDriver, line: OrderLine): Promise<void> {
  await db.run(
    `UPDATE order_lines SET
       product_id = ?, product_name = ?, category = ?, barcode = ?, sku = ?,
       ordered_qty = ?, received_qty = ?, source_price = ?, weight_kg = ?,
       unit_cost = ?, sale_price = ?, line_cost_total = ?
     WHERE id = ?`,
    [
      line.productId,
      line.productName,
      line.category,
      line.barcode,
      line.sku,
      line.orderedQty,
      line.receivedQty,
      line.sourcePrice,
      line.weightKg,
      line.unitCost,
      line.salePrice,
      line.lineCostTotal,
      line.id,
    ],
  );
}

export async function deleteOrderLine(db: SqlDriver, lineId: string): Promise<void> {
  await db.run("DELETE FROM order_lines WHERE id = ?", [lineId]);
}

export async function addReceivedQty(
  db: SqlDriver,
  lineId: string,
  qty: number,
): Promise<void> {
  await db.run(
    `UPDATE order_lines SET received_qty = MIN(ordered_qty, received_qty + ?) WHERE id = ?`,
    [qty, lineId],
  );
}

export async function recalcOrderTotals(db: SqlDriver, orderId: string): Promise<void> {
  const rows = await db.query(
    `SELECT COALESCE(SUM(ordered_qty), 0) AS qty, COALESCE(SUM(line_cost_total), 0) AS cost
     FROM order_lines WHERE order_id = ?`,
    [orderId],
  );
  await db.run("UPDATE orders SET total_qty = ?, total_cost = ? WHERE id = ?", [
    Number(rows[0]?.qty ?? 0),
    Number(rows[0]?.cost ?? 0),
    orderId,
  ]);
}

export async function setOrderStatus(
  db: SqlDriver,
  orderId: string,
  status: OrderStatus,
): Promise<void> {
  const now = new Date().toISOString();
  await db.run(
    `UPDATE orders SET status = ?, updated_at = ?,
       confirmed_at = CASE WHEN ? = 'confirmed' THEN COALESCE(confirmed_at, ?) ELSE confirmed_at END,
       received_at = CASE WHEN ? = 'received' THEN COALESCE(received_at, ?) ELSE received_at END
     WHERE id = ?`,
    [status, now, status, now, status, now, orderId],
  );
}

export async function countOrders(db: SqlDriver): Promise<Record<OrderStatus, number>> {
  const rows = await db.query("SELECT status, COUNT(*) AS c FROM orders GROUP BY status");
  const result: Record<OrderStatus, number> = { draft: 0, sent: 0, confirmed: 0, received: 0 };
  for (const row of rows) {
    const status = String(row.status) as OrderStatus;
    if (status in result) result[status] = Number(row.c ?? 0);
  }
  return result;
}
