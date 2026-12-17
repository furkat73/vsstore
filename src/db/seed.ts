import { priceProduct, todayIso } from "../domain/pricing";
import type { AppSettings, Category, OrderLine, Product } from "../domain/types";
import type { SqlDriver } from "./driver";
import { insertProduct } from "./repositories/products";
import { loadSettings, saveSettings } from "./repositories/settings";
import { uid } from "../domain/id";

interface SeedProduct {
  name: string;
  category: Category;
  description: string;
  sourcePrice: number;
  weightKg: number;
  stock: number;
  barcode: string;
  sku: string;
}

const DEMO_PRODUCTS: SeedProduct[] = [
  {
    name: "Bare Vanilla",
    category: "perfume",
    description: "Парфюмированный спрей · 250 мл",
    sourcePrice: 24,
    weightKg: 0.45,
    stock: 24,
    barcode: "6675581000017",
    sku: "VS-PRF-001",
  },
  {
    name: "Bombshell",
    category: "perfume",
    description: "Парфюмерная вода · 100 мл",
    sourcePrice: 58,
    weightKg: 0.35,
    stock: 8,
    barcode: "6675581000024",
    sku: "VS-PRF-002",
  },
  {
    name: "Tease",
    category: "perfume",
    description: "Парфюмерная вода · 50 мл",
    sourcePrice: 49,
    weightKg: 0.25,
    stock: 0,
    barcode: "6675581000031",
    sku: "VS-PRF-003",
  },
  {
    name: "Coconut Milk & Rose",
    category: "skincare",
    description: "Увлажняющий лосьон для тела · 236 мл",
    sourcePrice: 14.5,
    weightKg: 0.3,
    stock: 16,
    barcode: "6675582000016",
    sku: "VS-SKN-001",
  },
  {
    name: "Velvet Petals",
    category: "skincare",
    description: "Крем для тела · 200 мл",
    sourcePrice: 18,
    weightKg: 0.28,
    stock: 9,
    barcode: "6675582000023",
    sku: "VS-SKN-002",
  },
  {
    name: "Aqua Kiss",
    category: "skincare",
    description: "Гель для душа · 250 мл",
    sourcePrice: 12.9,
    weightKg: 0.32,
    stock: 3,
    barcode: "6675582000030",
    sku: "VS-SKN-003",
  },
  {
    name: "Satin Long Pajama",
    category: "pajamas",
    description: "Пижама · Dusty rose · размер M",
    sourcePrice: 42,
    weightKg: 0.6,
    stock: 12,
    barcode: "6675583000015",
    sku: "VS-PAJ-001",
  },
  {
    name: "Cotton Lounge Set",
    category: "pajamas",
    description: "Домашний костюм · Ivory · размер S",
    sourcePrice: 36,
    weightKg: 0.55,
    stock: 5,
    barcode: "6675583000022",
    sku: "VS-PAJ-002",
  },
  {
    name: "Modal Short Set",
    category: "pajamas",
    description: "Пижамный комплект · Black · размер L",
    sourcePrice: 32,
    weightKg: 0.4,
    stock: 2,
    barcode: "6675583000039",
    sku: "VS-PAJ-003",
  },
];

function buildProduct(seed: SeedProduct, settings: AppSettings): Product {
  const now = todayIso();
  const breakdown = priceProduct({
    sourcePrice: seed.sourcePrice,
    fxRateToUzs: settings.fxRateToUzs,
    weightKg: seed.weightKg,
    logisticsRatePerKg: settings.logisticsRatePerKg,
    markupMultiplier: settings.markupMultiplier,
    extraCostPerUnit: settings.extraCostPerUnit,
    roundStepUzs: settings.roundStepUzs,
  });

  return {
    id: uid(),
    name: seed.name,
    category: seed.category,
    sku: seed.sku,
    barcode: seed.barcode,
    description: seed.description,
    sourcePrice: seed.sourcePrice,
    fxRateToUzs: settings.fxRateToUzs,
    weightKg: seed.weightKg,
    logisticsRatePerKg: settings.logisticsRatePerKg,
    markupMultiplier: settings.markupMultiplier,
    extraCostPerUnit: settings.extraCostPerUnit,
    unitCost: breakdown.unitCost,
    salePrice: breakdown.salePrice,
    stockQty: seed.stock,
    reservedQty: 0,
    createdAt: now,
    updatedAt: now,
  };
}

/**
 * Демо-данные при первом запуске: товары трёх категорий и один отправленный
 * заказ, который можно провести по всей цепочке (заказ → приход → продажа).
 */
export async function seedDemoData(db: SqlDriver, settings: AppSettings): Promise<void> {
  const now = todayIso();
  const products = DEMO_PRODUCTS.map((seed) => buildProduct(seed, settings));

  await db.transaction(async (tx) => {
    for (const product of products) await insertProduct(tx, product);

    const vanilla = products[0];
    const lotion = products[3];
    const orderId = uid();
    const orderNumber = `ЗК-${settings.nextOrderNumber}`;

    await tx.run(
      `INSERT INTO orders (
         id, number, supplier, status, note, currency,
         fx_rate_to_uzs, logistics_rate_per_kg, markup_multiplier, round_step_uzs,
         total_qty, total_cost, created_at, updated_at, confirmed_at, received_at
       ) VALUES (?, ?, ?, 'sent', ?, 'USD', ?, ?, ?, ?, ?, ?, ?, ?, NULL, NULL)`,
      [
        orderId,
        orderNumber,
        "VS Distribution · Miami",
        "Плановое пополнение склада",
        settings.fxRateToUzs,
        settings.logisticsRatePerKg,
        settings.markupMultiplier,
        settings.roundStepUzs,
        0,
        0,
        now,
        now,
      ],
    );

    const lines: OrderLine[] = [
      {
        id: uid(),
        orderId,
        productId: vanilla.id,
        productName: vanilla.name,
        category: vanilla.category,
        barcode: vanilla.barcode,
        sku: vanilla.sku,
        orderedQty: 10,
        receivedQty: 0,
        sourcePrice: vanilla.sourcePrice,
        weightKg: vanilla.weightKg,
        unitCost: vanilla.unitCost,
        salePrice: vanilla.salePrice,
        lineCostTotal: vanilla.unitCost * 10,
      },
      {
        id: uid(),
        orderId,
        productId: lotion.id,
        productName: lotion.name,
        category: lotion.category,
        barcode: lotion.barcode,
        sku: lotion.sku,
        orderedQty: 6,
        receivedQty: 0,
        sourcePrice: lotion.sourcePrice,
        weightKg: lotion.weightKg,
        unitCost: lotion.unitCost,
        salePrice: lotion.salePrice,
        lineCostTotal: lotion.unitCost * 6,
      },
    ];

    for (const line of lines) {
      await tx.run(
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

    await tx.run(
      "UPDATE orders SET total_qty = ?, total_cost = ? WHERE id = ?",
      [16, lines.reduce((sum, line) => sum + line.lineCostTotal, 0), orderId],
    );
  });

  await saveSettings(db, {
    seededAt: now,
    nextOrderNumber: settings.nextOrderNumber + 1,
  });
}

/** Идемпотентный запуск демо-данных — только при самом первом открытии базы. */
export async function ensureSeedData(db: SqlDriver, settings: AppSettings): Promise<AppSettings> {
  if (settings.seededAt) return settings;
  await seedDemoData(db, settings);
  return loadSettings(db);
}
