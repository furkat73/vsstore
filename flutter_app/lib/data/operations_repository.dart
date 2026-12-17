import "../domain/models.dart";
import "../domain/pricing.dart";
import "app_database.dart";
import "mappers.dart";

class OperationsRepository {
  const OperationsRepository();

  Future<List<Operation>> list(SqlExecutor db, {OperationKind? kind, OperationStatus? status}) async {
    final where = <String>[];
    final args = <Object?>[];
    if (kind != null) {
      where.add("kind = ?");
      args.add(kind.name);
    }
    if (status != null) {
      where.add("status = ?");
      args.add(operationStatusToSql(status));
    }
    final rows = await db.query(
      "SELECT * FROM operations ${where.isEmpty ? "" : "WHERE ${where.join(" AND ")}"} "
      "ORDER BY created_at DESC",
      args,
    );
    return rows.map(mapOperation).toList();
  }

  Future<OperationWithLines?> byId(SqlExecutor db, String id) async {
    final rows = await db.query("SELECT * FROM operations WHERE id = ?", [id]);
    if (rows.isEmpty) return null;
    return OperationWithLines(operation: mapOperation(rows.first), lines: await lines(db, id));
  }

  Future<List<OperationLine>> lines(SqlExecutor db, String operationId) async {
    final rows = await db.query(
      "SELECT * FROM operation_lines WHERE operation_id = ? ORDER BY rowid",
      [operationId],
    );
    return rows.map(mapOperationLine).toList();
  }

  Future<OperationWithLines> create(
    SqlExecutor db,
    Operation operation,
    List<OperationLine> operationLines,
  ) async {
    final row = operationToRow(operation);
    await db.run(
      "INSERT INTO operations (${row.keys.join(", ")}) VALUES (${row.keys.map((_) => "?").join(", ")})",
      row.values.toList(),
    );
    for (final line in operationLines) {
      await insertLine(db, line);
    }
    await recalcTotals(db, operation.id);
    final saved = await byId(db, operation.id);
    if (saved == null) throw StateError("Не удалось создать операцию");
    return saved;
  }

  Future<void> insertLine(SqlExecutor db, OperationLine line) async {
    final row = operationLineToRow(line);
    await db.run(
      "INSERT INTO operation_lines (${row.keys.join(", ")}) VALUES (${row.keys.map((_) => "?").join(", ")})",
      row.values.toList(),
    );
  }

  Future<void> updateLine(SqlExecutor db, OperationLine line) async {
    await db.run(
      "UPDATE operation_lines SET product_id = ?, product_name = ?, barcode = ?, qty = ?, "
      "picked_qty = ?, unit_cost = ?, sale_price = ?, line_total = ? WHERE id = ?",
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
    await recalcTotals(db, line.operationId);
  }

  Future<void> deleteLine(SqlExecutor db, String lineId) async {
    final rows = await db.query("SELECT operation_id FROM operation_lines WHERE id = ?", [lineId]);
    await db.run("DELETE FROM operation_lines WHERE id = ?", [lineId]);
    if (rows.isNotEmpty) await recalcTotals(db, rows.first["operation_id"].toString());
  }

  Future<void> setStatus(
    SqlExecutor db,
    String operationId,
    OperationStatus status, {
    String? completedAt,
  }) async {
    await db.run(
      "UPDATE operations SET status = ?, updated_at = ?, completed_at = COALESCE(?, completed_at) "
      "WHERE id = ?",
      [operationStatusToSql(status), todayIso(), completedAt, operationId],
    );
  }

  Future<void> recalcTotals(SqlExecutor db, String operationId) async {
    final rows = await db.query(
      "SELECT COALESCE(SUM(qty), 0) AS qty, COALESCE(SUM(line_total), 0) AS amount "
      "FROM operation_lines WHERE operation_id = ?",
      [operationId],
    );
    final row = rows.isEmpty ? const <String, Object?>{} : rows.first;
    await db.run("UPDATE operations SET total_qty = ?, total_amount = ? WHERE id = ?", [
      toNumber(row["qty"]),
      toNumber(row["amount"]),
      operationId,
    ]);
  }

  Future<Map<OperationKind, ({int open, int done})>> countsByKind(SqlExecutor db) async {
    final rows = await db.query("SELECT kind, status, COUNT(*) AS c FROM operations GROUP BY kind, status");
    final result = <OperationKind, ({int open, int done})>{
      for (final kind in OperationKind.values) kind: (open: 0, done: 0),
    };
    for (final row in rows) {
      final kind = operationKindFromString(row["kind"]?.toString() ?? "");
      final status = row["status"]?.toString() ?? "";
      final count = toNumber(row["c"]).round();
      final current = result[kind]!;
      final isDone = status == "done" || status == "cancelled";
      result[kind] = isDone
          ? (open: current.open, done: current.done + count)
          : (open: current.open + count, done: current.done);
    }
    return result;
  }

  /// Лента последних операций для главного экрана.
  Future<List<Operation>> activity(SqlExecutor db, {int limit = 8}) async {
    final rows = await db.query(
      "SELECT * FROM operations ORDER BY datetime(created_at) DESC LIMIT ?",
      [limit],
    );
    return rows.map(mapOperation).toList();
  }

  Future<Operation?> byOrder(SqlExecutor db, String orderId, OperationKind kind) async {
    final rows = await db.query(
      "SELECT * FROM operations WHERE order_id = ? AND kind = ? ORDER BY created_at DESC LIMIT 1",
      [orderId, kind.name],
    );
    return rows.isEmpty ? null : mapOperation(rows.first);
  }
}
