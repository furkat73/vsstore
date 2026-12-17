import type {
  ActivityItem,
  Operation,
  OperationKind,
  OperationLine,
  OperationStatus,
  OperationWithLines,
} from "../../domain/types";
import type { SqlDriver } from "../driver";
import { mapOperation, mapOperationLine } from "../mappers";

export async function listOperations(
  db: SqlDriver,
  kind?: OperationKind,
  status?: OperationStatus,
): Promise<Operation[]> {
  const where: string[] = [];
  const params: string[] = [];
  if (kind) {
    where.push("kind = ?");
    params.push(kind);
  }
  if (status) {
    where.push("status = ?");
    params.push(status);
  }
  const rows = await db.query(
    `SELECT * FROM operations ${where.length ? `WHERE ${where.join(" AND ")}` : ""}
     ORDER BY created_at DESC`,
    params,
  );
  return rows.map(mapOperation);
}

export async function getOperation(
  db: SqlDriver,
  id: string,
): Promise<OperationWithLines | null> {
  const rows = await db.query("SELECT * FROM operations WHERE id = ?", [id]);
  if (!rows[0]) return null;
  const lines = await listOperationLines(db, id);
  return { ...mapOperation(rows[0]), lines };
}

export async function listOperationLines(
  db: SqlDriver,
  operationId: string,
): Promise<OperationLine[]> {
  const rows = await db.query(
    "SELECT * FROM operation_lines WHERE operation_id = ? ORDER BY rowid",
    [operationId],
  );
  return rows.map(mapOperationLine);
}

export async function createOperation(
  db: SqlDriver,
  operation: Operation,
  lines: OperationLine[],
): Promise<OperationWithLines> {
  await db.run(
    `INSERT INTO operations (
       id, number, kind, status, order_id, parent_id, partner, note,
       total_qty, total_amount, created_at, updated_at, completed_at
     ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    [
      operation.id,
      operation.number,
      operation.kind,
      operation.status,
      operation.orderId,
      operation.parentId,
      operation.partner,
      operation.note,
      operation.totalQty,
      operation.totalAmount,
      operation.createdAt,
      operation.updatedAt,
      operation.completedAt,
    ],
  );
  for (const line of lines) await insertOperationLine(db, line);
  await recalcOperationTotals(db, operation.id);

  const saved = await getOperation(db, operation.id);
  if (!saved) throw new Error("Не удалось создать операцию");
  return saved;
}

export async function insertOperationLine(
  db: SqlDriver,
  line: OperationLine,
): Promise<void> {
  await db.run(
    `INSERT INTO operation_lines (
       id, operation_id, product_id, product_name, barcode,
       qty, picked_qty, unit_cost, sale_price, line_total
     ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`,
    [
      line.id,
      line.operationId,
      line.productId,
      line.productName,
      line.barcode,
      line.qty,
      line.pickedQty,
      line.unitCost,
      line.salePrice,
      line.lineTotal,
    ],
  );
}

export async function updateOperationLine(
  db: SqlDriver,
  line: OperationLine,
): Promise<void> {
  await db.run(
    `UPDATE operation_lines SET
       product_id = ?, product_name = ?, barcode = ?, qty = ?, picked_qty = ?,
       unit_cost = ?, sale_price = ?, line_total = ?
     WHERE id = ?`,
    [
      line.productId,
      line.productName,
      line.barcode,
      line.qty,
      line.pickedQty,
      line.unitCost,
      line.salePrice,
      line.lineTotal,
      line.id,
    ],
  );
  await recalcOperationTotals(db, line.operationId);
}

export async function deleteOperationLine(db: SqlDriver, lineId: string): Promise<void> {
  const rows = await db.query("SELECT operation_id FROM operation_lines WHERE id = ?", [lineId]);
  await db.run("DELETE FROM operation_lines WHERE id = ?", [lineId]);
  if (rows[0]) await recalcOperationTotals(db, String(rows[0].operation_id));
}

export async function setOperationStatus(
  db: SqlDriver,
  operationId: string,
  status: OperationStatus,
  completedAt?: string | null,
): Promise<void> {
  await db.run(
    `UPDATE operations SET status = ?, updated_at = ?, completed_at = COALESCE(?, completed_at)
     WHERE id = ?`,
    [status, new Date().toISOString(), completedAt ?? null, operationId],
  );
}

export async function recalcOperationTotals(
  db: SqlDriver,
  operationId: string,
): Promise<void> {
  const rows = await db.query(
    `SELECT COALESCE(SUM(qty), 0) AS qty, COALESCE(SUM(line_total), 0) AS amount
     FROM operation_lines WHERE operation_id = ?`,
    [operationId],
  );
  await db.run("UPDATE operations SET total_qty = ?, total_amount = ? WHERE id = ?", [
    Number(rows[0]?.qty ?? 0),
    Number(rows[0]?.amount ?? 0),
    operationId,
  ]);
}

export async function countOperationsByKind(
  db: SqlDriver,
): Promise<Record<OperationKind, { open: number; done: number }>> {
  const rows = await db.query(
    `SELECT kind, status, COUNT(*) AS c FROM operations GROUP BY kind, status`,
  );
  const result: Record<OperationKind, { open: number; done: number }> = {
    receipt: { open: 0, done: 0 },
    sale: { open: 0, done: 0 },
    pick: { open: 0, done: 0 },
    shipment: { open: 0, done: 0 },
  };
  for (const row of rows) {
    const kind = String(row.kind) as OperationKind;
    if (!result[kind]) continue;
    const status = String(row.status);
    const count = Number(row.c ?? 0);
    if (status === "done" || status === "cancelled") result[kind].done += count;
    else result[kind].open += count;
  }
  return result;
}

/** Лента последних операций для главного экрана. */
export async function listActivity(db: SqlDriver, limit = 8): Promise<ActivityItem[]> {
  const rows = await db.query(
    `SELECT * FROM operations ORDER BY datetime(created_at) DESC LIMIT ?`,
    [limit],
  );
  return rows.map((row) => {
    const operation = mapOperation(row);
    return {
      id: operation.id,
      number: operation.number,
      kind: operation.kind,
      status: operation.status,
      partner: operation.partner,
      totalQty: operation.totalQty,
      totalAmount: operation.totalAmount,
      createdAt: operation.createdAt,
      completedAt: operation.completedAt,
    };
  });
}

export async function getOperationByOrder(
  db: SqlDriver,
  orderId: string,
  kind: OperationKind,
): Promise<Operation | null> {
  const rows = await db.query(
    `SELECT * FROM operations WHERE order_id = ? AND kind = ? ORDER BY created_at DESC LIMIT 1`,
    [orderId, kind],
  );
  return rows[0] ? mapOperation(rows[0]) : null;
}

export interface ProductMovement {
  operation: Operation;
  qty: number;
  unitCost: number;
  salePrice: number;
}

/** История движений товара: приходы, продажи, отгрузки. */
export async function listProductMovements(
  db: SqlDriver,
  productId: string,
  limit = 8,
): Promise<ProductMovement[]> {
  const rows = await db.query(
    `SELECT o.*, ol.qty AS line_qty, ol.unit_cost AS line_unit_cost, ol.sale_price AS line_sale_price
     FROM operation_lines ol
     JOIN operations o ON o.id = ol.operation_id
     WHERE ol.product_id = ?
     ORDER BY datetime(o.created_at) DESC
     LIMIT ?`,
    [productId, limit],
  );
  return rows.map((row) => ({
    operation: mapOperation(row),
    qty: Number(row.line_qty ?? 0),
    unitCost: Number(row.line_unit_cost ?? 0),
    salePrice: Number(row.line_sale_price ?? 0),
  }));
}
