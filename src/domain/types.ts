export type Category = "skincare" | "perfume" | "pajamas";

export const CATEGORY_META: Record<
  Category,
  { label: string; short: string; accent: string }
> = {
  skincare: { label: "Уход за кожей", short: "Уход", accent: "green" },
  perfume: { label: "Парфюмерия", short: "Парфюм", accent: "rose" },
  pajamas: { label: "Пижамы", short: "Пижамы", accent: "violet" },
};

export const CATEGORY_IDS: Category[] = ["skincare", "perfume", "pajamas"];

export function categoryLabel(category: Category): string {
  return CATEGORY_META[category]?.label ?? category;
}

export interface Product {
  id: string;
  name: string;
  category: Category;
  sku: string;
  barcode: string;
  description: string;
  /** Цена на сайте закупки в USD */
  sourcePrice: number;
  /** Курс USD → UZS на момент расчёта */
  fxRateToUzs: number;
  /** Вес единицы, кг */
  weightKg: number;
  /** Тариф логистики за кг, сум */
  logisticsRatePerKg: number;
  /** Множитель наценки */
  markupMultiplier: number;
  /** Прочие расходы на единицу, сум */
  extraCostPerUnit: number;
  /** Себестоимость единицы (средневзвешенная), сум */
  unitCost: number;
  /** Цена продажи, сум */
  salePrice: number;
  stockQty: number;
  reservedQty: number;
  createdAt: string;
  updatedAt: string;
}

export type ProductDraft = Omit<
  Product,
  "id" | "unitCost" | "salePrice" | "stockQty" | "reservedQty" | "createdAt" | "updatedAt"
> & {
  unitCost?: number;
  salePrice?: number;
  stockQty?: number;
  reservedQty?: number;
};

export type OrderStatus = "draft" | "sent" | "confirmed" | "received";

export const ORDER_STATUS_META: Record<OrderStatus, { label: string; tone: string }> = {
  draft: { label: "Черновик", tone: "neutral" },
  sent: { label: "Отправлен", tone: "violet" },
  confirmed: { label: "Подтверждён", tone: "amber" },
  received: { label: "Принят", tone: "green" },
};

export interface Order {
  id: string;
  number: string;
  supplier: string;
  status: OrderStatus;
  note: string;
  currency: string;
  fxRateToUzs: number;
  logisticsRatePerKg: number;
  markupMultiplier: number;
  roundStepUzs: number;
  totalQty: number;
  totalCost: number;
  createdAt: string;
  updatedAt: string;
  confirmedAt: string | null;
  receivedAt: string | null;
}

export interface OrderLine {
  id: string;
  orderId: string;
  productId: string | null;
  productName: string;
  category: Category;
  barcode: string;
  sku: string;
  orderedQty: number;
  receivedQty: number;
  sourcePrice: number;
  weightKg: number;
  unitCost: number;
  salePrice: number;
  lineCostTotal: number;
}

export type OrderWithLines = Order & { lines: OrderLine[] };

export type OperationKind = "receipt" | "sale" | "pick" | "shipment";

export const OPERATION_META: Record<
  OperationKind,
  { label: string; short: string; icon: string; accent: string }
> = {
  receipt: { label: "Приход", short: "Приход", icon: "download", accent: "rose" },
  sale: { label: "Продажа", short: "Продажа", icon: "tag", accent: "amber" },
  pick: { label: "Сборка", short: "Сборка", icon: "layers", accent: "green" },
  shipment: { label: "Отгрузка", short: "Отгрузка", icon: "truck", accent: "blue" },
};

export type OperationStatus = "draft" | "in_progress" | "ready" | "done" | "cancelled";

export const OPERATION_STATUS_META: Record<OperationStatus, { label: string; tone: string }> = {
  draft: { label: "Черновик", tone: "neutral" },
  in_progress: { label: "В работе", tone: "amber" },
  ready: { label: "Готово к отгрузке", tone: "violet" },
  done: { label: "Проведено", tone: "green" },
  cancelled: { label: "Отменено", tone: "neutral" },
};

export interface Operation {
  id: string;
  number: string;
  kind: OperationKind;
  status: OperationStatus;
  orderId: string | null;
  /** Связанная операция: сборка/отгрузка ссылаются на продажу. */
  parentId: string | null;
  partner: string;
  note: string;
  totalQty: number;
  totalAmount: number;
  createdAt: string;
  updatedAt: string;
  completedAt: string | null;
}

export interface OperationLine {
  id: string;
  operationId: string;
  productId: string;
  productName: string;
  barcode: string;
  qty: number;
  pickedQty: number;
  unitCost: number;
  salePrice: number;
  lineTotal: number;
}

export type OperationWithLines = Operation & { lines: OperationLine[] };

export interface PricingSettings {
  fxRateToUzs: number;
  logisticsRatePerKg: number;
  markupMultiplier: number;
  extraCostPerUnit: number;
  roundStepUzs: number;
}

export interface AppSettings extends PricingSettings {
  companyName: string;
  managerName: string;
  warehouse: string;
  currency: string;
  nextOrderNumber: number;
  nextOperationNumber: number;
  seededAt: string | null;
}

export interface StockSummary {
  stockQty: number;
  reservedQty: number;
  stockValue: number;
  retailValue: number;
  productCount: number;
}

export interface ActivityItem {
  id: string;
  number: string;
  kind: OperationKind;
  status: OperationStatus;
  partner: string;
  totalQty: number;
  totalAmount: number;
  createdAt: string;
  completedAt: string | null;
}
