import type {
  AppSettings,
  Category,
  Operation,
  OperationKind,
  OperationLine,
  OperationStatus,
  Order,
  OrderLine,
  OrderStatus,
  Product,
} from "../domain/types";
import { DEFAULT_PRICING } from "../domain/pricing";
import type { SqlRow, SqlValue } from "./driver";

const str = (value: SqlValue | undefined, fallback = ""): string =>
  value === null || value === undefined ? fallback : String(value);
const num = (value: SqlValue | undefined, fallback = 0): number => {
  const parsed = Number(value);
  return Number.isFinite(parsed) ? parsed : fallback;
};

export function mapProduct(row: SqlRow): Product {
  return {
    id: str(row.id),
    name: str(row.name),
    category: str(row.category, "perfume") as Category,
    sku: str(row.sku),
    barcode: str(row.barcode),
    description: str(row.description),
    sourcePrice: num(row.source_price),
    fxRateToUzs: num(row.fx_rate_to_uzs),
    weightKg: num(row.weight_kg),
    logisticsRatePerKg: num(row.logistics_rate_per_kg),
    markupMultiplier: num(row.markup_multiplier, DEFAULT_PRICING.markupMultiplier),
    extraCostPerUnit: num(row.extra_cost_per_unit),
    unitCost: num(row.unit_cost),
    salePrice: num(row.sale_price),
    stockQty: num(row.stock_qty),
    reservedQty: num(row.reserved_qty),
    createdAt: str(row.created_at),
    updatedAt: str(row.updated_at),
  };
}

export function mapOrder(row: SqlRow): Order {
  return {
    id: str(row.id),
    number: str(row.number),
    supplier: str(row.supplier),
    status: str(row.status, "draft") as OrderStatus,
    note: str(row.note),
    currency: str(row.currency, "USD"),
    fxRateToUzs: num(row.fx_rate_to_uzs),
    logisticsRatePerKg: num(row.logistics_rate_per_kg),
    markupMultiplier: num(row.markup_multiplier),
    roundStepUzs: num(row.round_step_uzs),
    totalQty: num(row.total_qty),
    totalCost: num(row.total_cost),
    createdAt: str(row.created_at),
    updatedAt: str(row.updated_at),
    confirmedAt: row.confirmed_at ? str(row.confirmed_at) : null,
    receivedAt: row.received_at ? str(row.received_at) : null,
  };
}

export function mapOrderLine(row: SqlRow): OrderLine {
  return {
    id: str(row.id),
    orderId: str(row.order_id),
    productId: row.product_id ? str(row.product_id) : null,
    productName: str(row.product_name),
    category: str(row.category, "perfume") as Category,
    barcode: str(row.barcode),
    sku: str(row.sku),
    orderedQty: num(row.ordered_qty),
    receivedQty: num(row.received_qty),
    sourcePrice: num(row.source_price),
    weightKg: num(row.weight_kg),
    unitCost: num(row.unit_cost),
    salePrice: num(row.sale_price),
    lineCostTotal: num(row.line_cost_total),
  };
}

export function mapOperation(row: SqlRow): Operation {
  return {
    id: str(row.id),
    number: str(row.number),
    kind: str(row.kind, "receipt") as OperationKind,
    status: str(row.status, "draft") as OperationStatus,
    orderId: row.order_id ? str(row.order_id) : null,
    parentId: row.parent_id ? str(row.parent_id) : null,
    partner: str(row.partner),
    note: str(row.note),
    totalQty: num(row.total_qty),
    totalAmount: num(row.total_amount),
    createdAt: str(row.created_at),
    updatedAt: str(row.updated_at),
    completedAt: row.completed_at ? str(row.completed_at) : null,
  };
}

export function mapOperationLine(row: SqlRow): OperationLine {
  return {
    id: str(row.id),
    operationId: str(row.operation_id),
    productId: str(row.product_id),
    productName: str(row.product_name),
    barcode: str(row.barcode),
    qty: num(row.qty),
    pickedQty: num(row.picked_qty),
    unitCost: num(row.unit_cost),
    salePrice: num(row.sale_price),
    lineTotal: num(row.line_total),
  };
}

const SETTING_DEFAULTS: AppSettings = {
  ...DEFAULT_PRICING,
  companyName: "Victoria’s Secret",
  managerName: "Анна Ковалева",
  warehouse: "Склад Москва",
  currency: "сум",
  nextOrderNumber: 1001,
  nextOperationNumber: 1001,
  seededAt: null,
};

export function mapSettings(rows: SqlRow[]): AppSettings {
  const values: Record<string, unknown> = {};
  for (const row of rows) {
    const key = str(row.key);
    const raw = str(row.value);
    try {
      values[key] = JSON.parse(raw);
    } catch {
      values[key] = raw;
    }
  }
  const pickNumber = (key: keyof AppSettings, fallback: number): number => {
    const value = Number(values[key]);
    return Number.isFinite(value) && value > 0 ? value : fallback;
  };
  const pickString = (key: keyof AppSettings, fallback: string): string =>
    typeof values[key] === "string" && String(values[key]).length ? String(values[key]) : fallback;

  return {
    fxRateToUzs: pickNumber("fxRateToUzs", SETTING_DEFAULTS.fxRateToUzs),
    logisticsRatePerKg: pickNumber("logisticsRatePerKg", SETTING_DEFAULTS.logisticsRatePerKg),
    markupMultiplier: pickNumber("markupMultiplier", SETTING_DEFAULTS.markupMultiplier),
    extraCostPerUnit: Number.isFinite(Number(values.extraCostPerUnit))
      ? Number(values.extraCostPerUnit)
      : SETTING_DEFAULTS.extraCostPerUnit,
    roundStepUzs: Number.isFinite(Number(values.roundStepUzs))
      ? Number(values.roundStepUzs)
      : SETTING_DEFAULTS.roundStepUzs,
    companyName: pickString("companyName", SETTING_DEFAULTS.companyName),
    managerName: pickString("managerName", SETTING_DEFAULTS.managerName),
    warehouse: pickString("warehouse", SETTING_DEFAULTS.warehouse),
    currency: pickString("currency", SETTING_DEFAULTS.currency),
    nextOrderNumber: pickNumber("nextOrderNumber", SETTING_DEFAULTS.nextOrderNumber),
    nextOperationNumber: pickNumber("nextOperationNumber", SETTING_DEFAULTS.nextOperationNumber),
    seededAt: typeof values.seededAt === "string" ? values.seededAt : null,
  };
}

export const APP_SETTING_DEFAULTS = SETTING_DEFAULTS;

export function toSqlValue(value: string | number | null | undefined): SqlValue {
  if (value === null || value === undefined) return null;
  return value;
}
