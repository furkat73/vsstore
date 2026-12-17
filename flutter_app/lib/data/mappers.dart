import "dart:convert";

import "../domain/models.dart";
import "../domain/pricing.dart";

String _str(Object? value, [String fallback = ""]) => value == null ? fallback : value.toString();

double _num(Object? value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? "") ?? fallback;
}

Product mapProduct(Map<String, Object?> row) => Product(
  id: _str(row["id"]),
  name: _str(row["name"]),
  category: categoryFromString(_str(row["category"], "perfume")),
  sku: _str(row["sku"]),
  barcode: _str(row["barcode"]),
  description: _str(row["description"]),
  imagePath: _str(row["image_path"]),
  sourcePrice: _num(row["source_price"]),
  fxRateToUzs: _num(row["fx_rate_to_uzs"]),
  weightKg: _num(row["weight_kg"]),
  logisticsRatePerKg: _num(row["logistics_rate_per_kg"]),
  markupMultiplier: _num(row["markup_multiplier"], defaultMarkupMultiplier),
  extraCostPerUnit: _num(row["extra_cost_per_unit"]),
  unitCost: _num(row["unit_cost"]),
  salePrice: _num(row["sale_price"]),
  stockQty: _num(row["stock_qty"]),
  reservedQty: _num(row["reserved_qty"]),
  createdAt: _str(row["created_at"]),
  updatedAt: _str(row["updated_at"]),
);

Map<String, Object?> productToRow(Product product) => {
  "id": product.id,
  "name": product.name,
  "category": product.category.name,
  "sku": product.sku,
  "barcode": product.barcode,
  "description": product.description,
  "image_path": product.imagePath,
  "source_price": product.sourcePrice,
  "fx_rate_to_uzs": product.fxRateToUzs,
  "weight_kg": product.weightKg,
  "logistics_rate_per_kg": product.logisticsRatePerKg,
  "markup_multiplier": product.markupMultiplier,
  "extra_cost_per_unit": product.extraCostPerUnit,
  "unit_cost": product.unitCost,
  "sale_price": product.salePrice,
  "stock_qty": product.stockQty,
  "reserved_qty": product.reservedQty,
  "created_at": product.createdAt,
  "updated_at": product.updatedAt,
};

Order mapOrder(Map<String, Object?> row) => Order(
  id: _str(row["id"]),
  number: _str(row["number"]),
  supplier: _str(row["supplier"]),
  status: orderStatusFromString(_str(row["status"], "draft")),
  note: _str(row["note"]),
  currency: _str(row["currency"], "USD"),
  fxRateToUzs: _num(row["fx_rate_to_uzs"]),
  logisticsRatePerKg: _num(row["logistics_rate_per_kg"]),
  markupMultiplier: _num(row["markup_multiplier"]),
  roundStepUzs: _num(row["round_step_uzs"]),
  totalQty: _num(row["total_qty"]),
  totalCost: _num(row["total_cost"]),
  createdAt: _str(row["created_at"]),
  updatedAt: _str(row["updated_at"]),
  confirmedAt: row["confirmed_at"] == null ? null : _str(row["confirmed_at"]),
  receivedAt: row["received_at"] == null ? null : _str(row["received_at"]),
);

Map<String, Object?> orderToRow(Order order) => {
  "id": order.id,
  "number": order.number,
  "supplier": order.supplier,
  "status": order.status.name,
  "note": order.note,
  "currency": order.currency,
  "fx_rate_to_uzs": order.fxRateToUzs,
  "logistics_rate_per_kg": order.logisticsRatePerKg,
  "markup_multiplier": order.markupMultiplier,
  "round_step_uzs": order.roundStepUzs,
  "total_qty": order.totalQty,
  "total_cost": order.totalCost,
  "created_at": order.createdAt,
  "updated_at": order.updatedAt,
  "confirmed_at": order.confirmedAt,
  "received_at": order.receivedAt,
};

OrderLine mapOrderLine(Map<String, Object?> row) => OrderLine(
  id: _str(row["id"]),
  orderId: _str(row["order_id"]),
  productId: row["product_id"] == null ? null : _str(row["product_id"]),
  productName: _str(row["product_name"]),
  category: categoryFromString(_str(row["category"], "perfume")),
  barcode: _str(row["barcode"]),
  sku: _str(row["sku"]),
  orderedQty: _num(row["ordered_qty"]),
  receivedQty: _num(row["received_qty"]),
  sourcePrice: _num(row["source_price"]),
  weightKg: _num(row["weight_kg"]),
  unitCost: _num(row["unit_cost"]),
  salePrice: _num(row["sale_price"]),
  lineCostTotal: _num(row["line_cost_total"]),
);

Map<String, Object?> orderLineToRow(OrderLine line) => {
  "id": line.id,
  "order_id": line.orderId,
  "product_id": line.productId,
  "product_name": line.productName,
  "category": line.category.name,
  "barcode": line.barcode,
  "sku": line.sku,
  "ordered_qty": line.orderedQty,
  "received_qty": line.receivedQty,
  "source_price": line.sourcePrice,
  "weight_kg": line.weightKg,
  "unit_cost": line.unitCost,
  "sale_price": line.salePrice,
  "line_cost_total": line.lineCostTotal,
};

Operation mapOperation(Map<String, Object?> row) => Operation(
  id: _str(row["id"]),
  number: _str(row["number"]),
  kind: operationKindFromString(_str(row["kind"], "receipt")),
  status: operationStatusFromString(_str(row["status"], "draft")),
  orderId: row["order_id"] == null ? null : _str(row["order_id"]),
  parentId: row["parent_id"] == null ? null : _str(row["parent_id"]),
  partner: _str(row["partner"]),
  note: _str(row["note"]),
  totalQty: _num(row["total_qty"]),
  totalAmount: _num(row["total_amount"]),
  createdAt: _str(row["created_at"]),
  updatedAt: _str(row["updated_at"]),
  completedAt: row["completed_at"] == null ? null : _str(row["completed_at"]),
);

Map<String, Object?> operationToRow(Operation operation) => {
  "id": operation.id,
  "number": operation.number,
  "kind": operation.kind.name,
  "status": operationStatusToSql(operation.status),
  "order_id": operation.orderId,
  "parent_id": operation.parentId,
  "partner": operation.partner,
  "note": operation.note,
  "total_qty": operation.totalQty,
  "total_amount": operation.totalAmount,
  "created_at": operation.createdAt,
  "updated_at": operation.updatedAt,
  "completed_at": operation.completedAt,
};

OperationLine mapOperationLine(Map<String, Object?> row) => OperationLine(
  id: _str(row["id"]),
  operationId: _str(row["operation_id"]),
  productId: _str(row["product_id"]),
  productName: _str(row["product_name"]),
  barcode: _str(row["barcode"]),
  qty: _num(row["qty"]),
  pickedQty: _num(row["picked_qty"]),
  unitCost: _num(row["unit_cost"]),
  salePrice: _num(row["sale_price"]),
  lineTotal: _num(row["line_total"]),
);

Map<String, Object?> operationLineToRow(OperationLine line) => {
  "id": line.id,
  "operation_id": line.operationId,
  "product_id": line.productId,
  "product_name": line.productName,
  "barcode": line.barcode,
  "qty": line.qty,
  "picked_qty": line.pickedQty,
  "unit_cost": line.unitCost,
  "sale_price": line.salePrice,
  "line_total": line.lineTotal,
};

const AppSettings defaultSettings = AppSettings(
  fxRateToUzs: defaultFxRateToUzs,
  logisticsRatePerKg: defaultLogisticsRatePerKg,
  markupMultiplier: defaultMarkupMultiplier,
  extraCostPerUnit: defaultExtraCostPerUnit,
  roundStepUzs: defaultRoundStepUzs,
  companyName: "Victoria’s Secret",
  managerName: "Анна Ковалева",
  warehouse: "Склад Москва",
  currency: "сум",
  nextOrderNumber: 1001,
  nextOperationNumber: 1001,
  seededAt: null,
);

AppSettings mapSettings(List<Map<String, Object?>> rows) {
  final values = <String, Object?>{};
  for (final row in rows) {
    final key = _str(row["key"]);
    final raw = _str(row["value"]);
    try {
      values[key] = jsonDecode(raw);
    } catch (_) {
      values[key] = raw;
    }
  }

  int pickNumber(String key, int fallback) {
    final parsed = int.tryParse(_str(values[key]));
    return parsed != null && parsed > 0 ? parsed : fallback;
  }

  double pickDouble(String key, double fallback) {
    final parsed = double.tryParse(_str(values[key]));
    return parsed ?? fallback;
  }

  String pickString(String key, String fallback) {
    final value = values[key];
    if (value is String && value.isNotEmpty) return value;
    return fallback;
  }

  return AppSettings(
    fxRateToUzs: pickDouble("fxRateToUzs", defaultFxRateToUzs),
    logisticsRatePerKg: pickDouble("logisticsRatePerKg", defaultLogisticsRatePerKg),
    markupMultiplier: pickDouble("markupMultiplier", defaultMarkupMultiplier),
    extraCostPerUnit: pickDouble("extraCostPerUnit", defaultExtraCostPerUnit),
    roundStepUzs: pickDouble("roundStepUzs", defaultRoundStepUzs),
    companyName: pickString("companyName", defaultSettings.companyName),
    managerName: pickString("managerName", defaultSettings.managerName),
    warehouse: pickString("warehouse", defaultSettings.warehouse),
    currency: pickString("currency", defaultSettings.currency),
    nextOrderNumber: pickNumber("nextOrderNumber", defaultSettings.nextOrderNumber),
    nextOperationNumber: pickNumber("nextOperationNumber", defaultSettings.nextOperationNumber),
    seededAt: values["seededAt"] is String ? values["seededAt"] as String : null,
  );
}
