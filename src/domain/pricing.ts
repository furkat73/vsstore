import type { PricingSettings } from "./types";

/**
 * Тарифы по умолчанию. Меняются в «Профиль → Параметры расчёта» и сохраняются
 * в SQLite (таблица settings), поэтому применяются к новым товарам и заказам.
 */
export const DEFAULT_PRICING: PricingSettings = {
  fxRateToUzs: 12750,
  logisticsRatePerKg: 12100,
  markupMultiplier: 3,
  extraCostPerUnit: 0,
  roundStepUzs: 1000,
};

export interface PricingInput {
  /** Цена на сайте закупки, USD */
  sourcePrice: number;
  /** Курс USD → UZS */
  fxRateToUzs: number;
  /** Вес единицы, кг */
  weightKg: number;
  /** Тариф логистики за кг, сум */
  logisticsRatePerKg: number;
  /** Множитель наценки */
  markupMultiplier: number;
  /** Прочие расходы на единицу, сум */
  extraCostPerUnit: number;
  /** Шаг округления вверх, сум (0 — без округления) */
  roundStepUzs: number;
}

export interface PriceBreakdown {
  sourcePrice: number;
  goodsCostUzs: number;
  logisticsCostUzs: number;
  extraCostUzs: number;
  unitCost: number;
  markupMultiplier: number;
  rawSalePrice: number;
  salePrice: number;
  marginUzs: number;
  marginPercent: number;
}

const num = (value: number | string | null | undefined): number => {
  const parsed = typeof value === "number" ? value : Number.parseFloat(String(value ?? 0));
  return Number.isFinite(parsed) ? parsed : 0;
};

export const toNumber = num;

/** Округление денег до двух знаков (себестоимость может быть дробной). */
export function roundMoney(value: number): number {
  return Math.round(num(value) * 100) / 100;
}

/** Округление вверх до шага. Шаг <= 0 отключает округление. */
export function roundUpToStep(value: number, step: number): number {
  const safeValue = num(value);
  const safeStep = num(step);
  if (safeStep <= 0) return roundMoney(safeValue);
  return Math.ceil(safeValue / safeStep) * safeStep;
}

/**
 * unitCost = sourcePrice * fxRateToUzs + weightKg * logisticsRatePerKg + extraCostPerUnit
 */
export function calcUnitCost(input: {
  sourcePrice: number;
  fxRateToUzs: number;
  weightKg: number;
  logisticsRatePerKg: number;
  extraCostPerUnit?: number;
}): number {
  return roundMoney(
    num(input.sourcePrice) * num(input.fxRateToUzs) +
      num(input.weightKg) * num(input.logisticsRatePerKg) +
      num(input.extraCostPerUnit),
  );
}

/**
 * salePrice = ceil(unitCost * markup / step) * step
 */
export function calcSalePrice(input: {
  unitCost: number;
  markupMultiplier: number;
  roundStepUzs: number;
}): number {
  const raw = num(input.unitCost) * num(input.markupMultiplier);
  return roundUpToStep(raw, input.roundStepUzs);
}

export function priceProduct(input: Partial<PricingInput>): PriceBreakdown {
  const sourcePrice = num(input.sourcePrice);
  const fxRateToUzs = num(input.fxRateToUzs ?? DEFAULT_PRICING.fxRateToUzs);
  const weightKg = num(input.weightKg);
  const logisticsRatePerKg = num(input.logisticsRatePerKg ?? DEFAULT_PRICING.logisticsRatePerKg);
  const markupMultiplier = num(input.markupMultiplier ?? DEFAULT_PRICING.markupMultiplier);
  const extraCostPerUnit = num(input.extraCostPerUnit);
  const roundStepUzs = num(input.roundStepUzs ?? DEFAULT_PRICING.roundStepUzs);

  const goodsCostUzs = roundMoney(sourcePrice * fxRateToUzs);
  const logisticsCostUzs = roundMoney(weightKg * logisticsRatePerKg);
  const unitCost = roundMoney(goodsCostUzs + logisticsCostUzs + extraCostPerUnit);
  const rawSalePrice = roundMoney(unitCost * markupMultiplier);
  const salePrice = roundUpToStep(rawSalePrice, roundStepUzs);
  const marginUzs = roundMoney(salePrice - unitCost);

  return {
    sourcePrice,
    goodsCostUzs,
    logisticsCostUzs,
    extraCostUzs: roundMoney(extraCostPerUnit),
    unitCost,
    markupMultiplier,
    rawSalePrice,
    salePrice,
    marginUzs,
    marginPercent: salePrice > 0 ? (marginUzs / salePrice) * 100 : 0,
  };
}

/**
 * Средневзвешенная себестоимость при поступлении партии.
 * ((currentQty * currentCost) + (incomingQty * incomingCost)) / (currentQty + incomingQty)
 * Если сумма остатков <= 0 — себестоимость 0.
 */
export function weightedAverageCost(
  currentQty: number,
  currentUnitCost: number,
  incomingQty: number,
  incomingUnitCost: number,
): number {
  const qtyA = num(currentQty);
  const qtyB = num(incomingQty);
  const total = qtyA + qtyB;
  if (total <= 0) return 0;
  return roundMoney((qtyA * num(currentUnitCost) + qtyB * num(incomingUnitCost)) / total);
}

/** Свободный остаток: stock - reserved */
export function availableQty(stockQty: number, reservedQty: number): number {
  return Math.max(0, num(stockQty) - num(reservedQty));
}

const uzsFormatter = new Intl.NumberFormat("ru-RU", {
  maximumFractionDigits: 0,
});

const usdFormatter = new Intl.NumberFormat("ru-RU", {
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
});

/** 12 500 000 → «12 500 000 сум» */
export function formatMoney(value: number, currency = "сум", fractionDigits = 0): string {
  const safe = num(value);
  const formatted =
    fractionDigits > 0
      ? new Intl.NumberFormat("ru-RU", {
          minimumFractionDigits: fractionDigits,
          maximumFractionDigits: fractionDigits,
        }).format(safe)
      : uzsFormatter.format(safe);
  return `${formatted} ${currency}`.trim();
}

export function formatUsd(value: number): string {
  return `$${usdFormatter.format(num(value))}`;
}

export function formatCompact(value: number): string {
  const safe = num(value);
  if (safe >= 1_000_000_000) return `${(safe / 1_000_000_000).toFixed(1)} млрд`;
  if (safe >= 1_000_000) return `${(safe / 1_000_000).toFixed(1)} млн`;
  if (safe >= 1_000) return `${Math.round(safe / 1000)} тыс.`;
  return uzsFormatter.format(safe);
}

export function formatWeight(value: number): string {
  const safe = num(value);
  if (safe > 0 && safe < 1) return `${Math.round(safe * 1000)} г`;
  return `${safe.toFixed(safe % 1 === 0 ? 0 : 2)} кг`;
}

export function formatQty(value: number): string {
  return new Intl.NumberFormat("ru-RU", { maximumFractionDigits: 0 }).format(num(value));
}

/** Русское склонение: pluralRu(3, ["товар", "товара", "товаров"]) → "товара". */
export function pluralRu(count: number, forms: [string, string, string]): string {
  const safe = Math.abs(Math.trunc(num(count)));
  const tail = safe % 100;
  if (tail >= 11 && tail <= 14) return forms[2];
  const last = safe % 10;
  if (last === 1) return forms[0];
  if (last >= 2 && last <= 4) return forms[1];
  return forms[2];
}

export function formatDate(iso: string | null, withTime = false): string {
  if (!iso) return "—";
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return "—";
  const formatted = new Intl.DateTimeFormat("ru-RU", {
    day: "2-digit",
    month: "short",
    ...(withTime ? { hour: "2-digit", minute: "2-digit" } : {}),
  }).format(date);
  return withTime ? `${formatted.replace(",", " ·")}` : formatted;
}

export function todayIso(): string {
  return new Date().toISOString();
}
