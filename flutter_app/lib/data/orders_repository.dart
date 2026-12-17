import "../domain/models.dart";
import "../domain/pricing.dart";
import "app_database.dart";
import "mappers.dart";

class OrdersRepository {
  const OrdersRepository();

  Future<List<Order>> list(SqlExecutor db, {OrderStatus? status}) async {
    final rows = status == null
        ? await db.query("SELECT * FROM orders ORDER BY created_at DESC")
        : await db.query("SELECT * FROM orders WHERE status = ? ORDER BY created_at DESC", [status.name]);
    return rows.map(mapOrder).toList();
  }

  Future<OrderWithLines?> byId(SqlExecutor db, String id) async {
    final rows = await db.query("SELECT * FROM orders WHERE id = ?", [id]);
    if (rows.isEmpty) return null;
    return OrderWithLines(order: mapOrder(rows.first), lines: await lines(db, id));
  }

  Future<List<OrderLine>> lines(SqlExecutor db, String orderId) async {
    final rows = await db.query(
      "SELECT * FROM order_lines WHERE order_id = ? ORDER BY rowid",
      [orderId],
    );
    return rows.map(mapOrderLine).toList();
  }

  Future<OrderWithLines> create(SqlExecutor db, Order order, List<OrderLine> orderLines) async {
    final row = orderToRow(order);
    await db.run(
      "INSERT INTO orders (${row.keys.join(", ")}) VALUES (${row.keys.map((_) => "?").join(", ")})",
      row.values.toList(),
    );
    for (final line in orderLines) {
      await insertLine(db, line);
    }
    await recalcTotals(db, order.id);
    final saved = await byId(db, order.id);
    if (saved == null) throw StateError("Не удалось создать заказ");
    return saved;
  }

  Future<void> insertLine(SqlExecutor db, OrderLine line) async {
    final row = orderLineToRow(line);
    await db.run(
      "INSERT INTO order_lines (${row.keys.join(", ")}) VALUES (${row.keys.map((_) => "?").join(", ")})",
      row.values.toList(),
    );
  }

  Future<void> deleteLine(SqlExecutor db, String lineId) async {
    await db.run("DELETE FROM order_lines WHERE id = ?", [lineId]);
  }

  Future<void> addReceivedQty(SqlExecutor db, String lineId, num qty) async {
    await db.run(
      "UPDATE order_lines SET received_qty = MIN(ordered_qty, received_qty + ?) WHERE id = ?",
      [qty, lineId],
    );
  }

  Future<void> recalcTotals(SqlExecutor db, String orderId) async {
    final rows = await db.query(
      "SELECT COALESCE(SUM(ordered_qty), 0) AS qty, COALESCE(SUM(line_cost_total), 0) AS cost "
      "FROM order_lines WHERE order_id = ?",
      [orderId],
    );
    final row = rows.isEmpty ? const <String, Object?>{} : rows.first;
    await db.run("UPDATE orders SET total_qty = ?, total_cost = ? WHERE id = ?", [
      toNumber(row["qty"]),
      toNumber(row["cost"]),
      orderId,
    ]);
  }

  Future<void> setStatus(SqlExecutor db, String orderId, OrderStatus status) async {
    final now = todayIso();
    await db.run(
      "UPDATE orders SET status = ?, updated_at = ?, "
      "confirmed_at = CASE WHEN ? = 'confirmed' THEN COALESCE(confirmed_at, ?) ELSE confirmed_at END, "
      "received_at = CASE WHEN ? = 'received' THEN COALESCE(received_at, ?) ELSE received_at END "
      "WHERE id = ?",
      [status.name, now, status.name, now, status.name, now, orderId],
    );
  }

  Future<Map<OrderStatus, int>> counts(SqlExecutor db) async {
    final rows = await db.query("SELECT status, COUNT(*) AS c FROM orders GROUP BY status");
    final result = <OrderStatus, int>{
      OrderStatus.draft: 0,
      OrderStatus.sent: 0,
      OrderStatus.confirmed: 0,
      OrderStatus.received: 0,
    };
    for (final row in rows) {
      final status = orderStatusFromString(row["status"]?.toString() ?? "");
      result[status] = toNumber(row["c"]).round();
    }
    return result;
  }
}
