import {
  availableQty,
  calcSalePrice,
  calcUnitCost,
  priceProduct,
  roundMoney,
  todayIso,
} from "../domain/pricing";
import { uid } from "../domain/id";
import { barcodeCandidates, normalizeBarcode } from "../domain/barcode";
import type {
  AppSettings,
  Category,
  OperationKind,
  OperationLine,
  OperationWithLines,
  OrderLine,
  OrderStatus,
  OrderWithLines,
  Product,
} from "../domain/types";
import type { SqlDriver } from "../db/driver";
import {
  bindBarcode,
  findProductByBarcode,
  findProductByCode,
  findProductBySku,
  getProduct,
  insertProduct,
  reserveStock,
  shipStock,
  updateProduct,
} from "../db/repositories/products";
import {
  addReceivedQty,
  createOrder as insertOrder,
  deleteOrderLine,
  getOrder,
  insertOrderLine,
  listOrderLines,
  recalcOrderTotals,
  setOrderStatus,
} from "../db/repositories/orders";
import {
  createOperation as insertOperation,
  deleteOperationLine,
  getOperation,
  insertOperationLine,
  listOperationLines,
  recalcOperationTotals,
  setOperationStatus,
  updateOperationLine,
} from "../db/repositories/operations";

const NUMBER_PREFIX: Record<OperationKind, string> = {
  receipt: "ПРХ",
  sale: "ПРД",
  pick: "СБР",
  shipment: "ОТГ",
};

async function allocateNumber(
  tx: SqlDriver,
  key: "nextOrderNumber" | "nextOperationNumber",
  prefix: string,
): Promise<string> {
  const rows = await tx.query("SELECT value FROM settings WHERE key = ?", [key]);
  let current = 1001;
  if (rows[0]) {
    const parsed = Number(JSON.parse(String(rows[0].value)));
    if (Number.isFinite(parsed) && parsed > 0) current = parsed;
  }
  await tx.run(
    `INSERT INTO settings (key, value) VALUES (?, ?)
     ON CONFLICT (key) DO UPDATE SET value = excluded.value`,
    [key, JSON.stringify(current + 1)],
  );
  return `${prefix}-${current}`;
}

async function uniqueSku(tx: SqlDriver, desired: string, category: Category): Promise<string> {
  const base = desired.trim() || `VS-${category.slice(0, 3).toUpperCase()}-${Date.now() % 100000}`;
  let candidate = base;
  let attempt = 1;
  while (await findProductBySku(tx, candidate)) {
    attempt += 1;
    candidate = `${base}-${attempt}`;
  }
  return candidate;
}

async function assertBarcodeFree(
  tx: SqlDriver,
  barcode: string,
  exceptProductId?: string,
): Promise<void> {
  if (!barcode.trim()) return;
  const existing = await findProductByBarcode(tx, barcode);
  if (existing && existing.id !== exceptProductId) {
    throw new Error(`Штрихкод ${barcode} уже привязан к «${existing.name}»`);
  }
}

/* ------------------------------------------------------------------ */
/* Товары                                                              */
/* ------------------------------------------------------------------ */

export interface ProductInput {
  name: string;
  category: Category;
  sku: string;
  barcode: string;
  description: string;
  sourcePrice: number;
  weightKg: number;
  fxRateToUzs?: number;
  logisticsRatePerKg?: number;
  markupMultiplier?: number;
  extraCostPerUnit?: number;
  roundStepUzs?: number;
  stockQty?: number;
}

export function productPricing(settings: AppSettings, input: ProductInput) {
  return priceProduct({
    sourcePrice: input.sourcePrice,
    fxRateToUzs: input.fxRateToUzs ?? settings.fxRateToUzs,
    weightKg: input.weightKg,
    logisticsRatePerKg: input.logisticsRatePerKg ?? settings.logisticsRatePerKg,
    markupMultiplier: input.markupMultiplier ?? settings.markupMultiplier,
    extraCostPerUnit: input.extraCostPerUnit ?? settings.extraCostPerUnit,
    roundStepUzs: input.roundStepUzs ?? settings.roundStepUzs,
  });
}

export async function createProduct(
  db: SqlDriver,
  settings: AppSettings,
  input: ProductInput,
): Promise<Product> {
  const name = input.name.trim();
  if (!name) throw new Error("Укажите наименование товара");
  await assertBarcodeFree(db, input.barcode);

  const breakdown = productPricing(settings, input);
  const now = todayIso();
  const product: Product = {
    id: uid(),
    name,
    category: input.category,
    sku: await uniqueSku(db, input.sku, input.category),
    barcode: normalizeBarcode(input.barcode),
    description: input.description.trim(),
    sourcePrice: input.sourcePrice,
    fxRateToUzs: input.fxRateToUzs ?? settings.fxRateToUzs,
    weightKg: input.weightKg,
    logisticsRatePerKg: input.logisticsRatePerKg ?? settings.logisticsRatePerKg,
    markupMultiplier: input.markupMultiplier ?? settings.markupMultiplier,
    extraCostPerUnit: input.extraCostPerUnit ?? settings.extraCostPerUnit,
    unitCost: breakdown.unitCost,
    salePrice: breakdown.salePrice,
    stockQty: Math.max(0, input.stockQty ?? 0),
    reservedQty: 0,
    createdAt: now,
    updatedAt: now,
  };
  await insertProduct(db, product);
  return product;
}

export async function saveProduct(
  db: SqlDriver,
  settings: AppSettings,
  product: Product,
  input: ProductInput,
): Promise<Product> {
  const name = input.name.trim();
  if (!name) throw new Error("Укажите наименование товара");
  await assertBarcodeFree(db, input.barcode, product.id);

  const breakdown = productPricing(settings, input);
  const desiredSku = input.sku.trim() || product.sku;
  const skuTaken = await findProductBySku(db, desiredSku);
  const updated: Product = {
    ...product,
    name,
    category: input.category,
    sku: !skuTaken || skuTaken.id === product.id ? desiredSku : await uniqueSku(db, desiredSku, input.category),
    barcode: normalizeBarcode(input.barcode),
    description: input.description.trim(),
    sourcePrice: input.sourcePrice,
    fxRateToUzs: input.fxRateToUzs ?? settings.fxRateToUzs,
    weightKg: input.weightKg,
    logisticsRatePerKg: input.logisticsRatePerKg ?? settings.logisticsRatePerKg,
    markupMultiplier: input.markupMultiplier ?? settings.markupMultiplier,
    extraCostPerUnit: input.extraCostPerUnit ?? settings.extraCostPerUnit,
    unitCost: breakdown.unitCost,
    salePrice: breakdown.salePrice,
    stockQty: Math.max(0, input.stockQty ?? product.stockQty),
    updatedAt: todayIso(),
  };
  await updateProduct(db, updated);
  return updated;
}

export async function attachBarcode(
  db: SqlDriver,
  productId: string,
  barcode: string,
): Promise<void> {
  await assertBarcodeFree(db, barcode, productId);
  await bindBarcode(db, productId, normalizeBarcode(barcode));
}

/* ------------------------------------------------------------------ */
/* Заказы                                                              */
/* ------------------------------------------------------------------ */

export interface OrderLineInput {
  productId: string | null;
  productName: string;
  category: Category;
  barcode: string;
  sku: string;
  orderedQty: number;
  sourcePrice: number;
  weightKg: number;
}

export interface OrderInput {
  supplier: string;
  note: string;
  lines: OrderLineInput[];
}

export function buildOrderLine(
  settings: AppSettings,
  orderId: string,
  input: OrderLineInput,
): OrderLine {
  const unitCost = calcUnitCost({
    sourcePrice: input.sourcePrice,
    fxRateToUzs: settings.fxRateToUzs,
    weightKg: input.weightKg,
    logisticsRatePerKg: settings.logisticsRatePerKg,
    extraCostPerUnit: settings.extraCostPerUnit,
  });
  const salePrice = calcSalePrice({
    unitCost,
    markupMultiplier: settings.markupMultiplier,
    roundStepUzs: settings.roundStepUzs,
  });
  return {
    id: uid(),
    orderId,
    productId: input.productId,
    productName: input.productName.trim(),
    category: input.category,
    barcode: input.barcode.trim(),
    sku: input.sku.trim(),
    orderedQty: Math.max(0, input.orderedQty),
    receivedQty: 0,
    sourcePrice: input.sourcePrice,
    weightKg: input.weightKg,
    unitCost,
    salePrice,
    lineCostTotal: roundMoney(unitCost * Math.max(0, input.orderedQty)),
  };
}

export async function createOrder(
  db: SqlDriver,
  settings: AppSettings,
  input: OrderInput,
): Promise<OrderWithLines> {
  if (!input.lines.length) throw new Error("Добавьте хотя бы одну позицию в заказ");
  const now = todayIso();

  const order = {
    id: uid(),
    number: "ЗК-0",
    supplier: input.supplier.trim(),
    status: "draft" as OrderStatus,
    note: input.note.trim(),
    currency: "USD",
    fxRateToUzs: settings.fxRateToUzs,
    logisticsRatePerKg: settings.logisticsRatePerKg,
    markupMultiplier: settings.markupMultiplier,
    roundStepUzs: settings.roundStepUzs,
    totalQty: 0,
    totalCost: 0,
    createdAt: now,
    updatedAt: now,
    confirmedAt: null,
    receivedAt: null,
  };

  const orderId = order.id;
  const lines = input.lines.map((line) => buildOrderLine(settings, orderId, line));

  const created = await db.transaction(async (tx) => {
    order.number = await allocateNumber(tx, "nextOrderNumber", "ЗК");
    return insertOrder(tx, order, lines);
  });
  return created;
}

export async function updateDraftOrder(
  db: SqlDriver,
  settings: AppSettings,
  orderId: string,
  input: OrderInput,
): Promise<OrderWithLines> {
  const existing = await getOrder(db, orderId);
  if (!existing) throw new Error("Заказ не найден");
  if (existing.status !== "draft") {
    throw new Error("Редактировать можно только черновик заказа");
  }
  if (!input.lines.length) throw new Error("В заказе должна быть хотя бы одна позиция");

  const lines = input.lines.map((line) => {
    const previous = line.productId
      ? existing.lines.find((item) => item.productId === line.productId)
      : existing.lines.find((item) => item.productName === line.productName.trim());
    return {
      ...buildOrderLine(settings, orderId, line),
      id: previous?.id ?? uid(),
    };
  });

  await db.transaction(async (tx) => {
    await tx.run(
      `UPDATE orders SET supplier = ?, note = ?, fx_rate_to_uzs = ?, logistics_rate_per_kg = ?,
         markup_multiplier = ?, round_step_uzs = ?, updated_at = ? WHERE id = ?`,
      [
        input.supplier.trim(),
        input.note.trim(),
        settings.fxRateToUzs,
        settings.logisticsRatePerKg,
        settings.markupMultiplier,
        settings.roundStepUzs,
        todayIso(),
        orderId,
      ],
    );
    for (const line of existing.lines) await deleteOrderLine(tx, line.id);
    for (const line of lines) await insertOrderLine(tx, line);
    await recalcOrderTotals(tx, orderId);
  });

  const saved = await getOrder(db, orderId);
  if (!saved) throw new Error("Заказ не найден");
  return saved;
}

export async function changeOrderStatus(
  db: SqlDriver,
  orderId: string,
  status: OrderStatus,
): Promise<void> {
  await setOrderStatus(db, orderId, status);
}

/** Товар для позиции заказа, у которой ещё нет карточки на складе. */
async function ensureProductForOrderLine(
  db: SqlDriver,
  line: OrderLine,
): Promise<string> {
  if (line.productId) return line.productId;

  if (line.barcode) {
    const byBarcode = await findProductByBarcode(db, line.barcode);
    if (byBarcode) {
      await db.run("UPDATE order_lines SET product_id = ? WHERE id = ?", [byBarcode.id, line.id]);
      return byBarcode.id;
    }
  }

  const now = todayIso();
  const product: Product = {
    id: uid(),
    name: line.productName,
    category: line.category,
    sku: await uniqueSku(db, line.sku, line.category),
    barcode: normalizeBarcode(line.barcode),
    description: "",
    sourcePrice: line.sourcePrice,
    fxRateToUzs: 0,
    weightKg: line.weightKg,
    logisticsRatePerKg: 0,
    markupMultiplier: 3,
    extraCostPerUnit: 0,
    unitCost: line.unitCost,
    salePrice: line.salePrice,
    stockQty: 0,
    reservedQty: 0,
    createdAt: now,
    updatedAt: now,
  };
  await insertProduct(db, product);
  await db.run("UPDATE order_lines SET product_id = ? WHERE id = ?", [product.id, line.id]);
  return product.id;
}

/**
 * Подтверждённый заказ → Приход. Создаёт черновик прихода по недополученным
 * позициям; если приход уже создан — возвращает его.
 */
export async function createReceiptFromOrder(
  db: SqlDriver,
  orderId: string,
): Promise<OperationWithLines> {
  const order = await getOrder(db, orderId);
  if (!order) throw new Error("Заказ не найден");
  if (order.status === "draft" || order.status === "sent") {
    throw new Error("Сначала подтвердите заказ поставщиком");
  }

  const existing = await db.query(
    `SELECT * FROM operations
     WHERE order_id = ? AND kind = 'receipt' AND status IN ('draft','in_progress')
     ORDER BY created_at DESC LIMIT 1`,
    [orderId],
  );
  if (existing[0]) {
    const operation = await getOperation(db, String(existing[0].id));
    if (operation) return operation;
  }

  const pending = order.lines.filter((line) => line.orderedQty - line.receivedQty > 0);
  if (!pending.length) throw new Error("Все позиции заказа уже приняты на склад");

  return db.transaction(async (tx) => {
    const number = await allocateNumber(tx, "nextOperationNumber", NUMBER_PREFIX.receipt);
    const operationId = uid();
    const now = todayIso();
    const operation = {
      id: operationId,
      number,
      kind: "receipt" as OperationKind,
      status: "draft" as const,
      orderId,
      parentId: null,
      partner: order.supplier,
      note: `Приход по заказу ${order.number}`,
      totalQty: 0,
      totalAmount: 0,
      createdAt: now,
      updatedAt: now,
      completedAt: null,
    };

    const lines: OperationLine[] = [];
    for (const line of pending) {
      const productId = await ensureProductForOrderLine(tx, line);
      lines.push({
        id: uid(),
        operationId,
        productId,
        productName: line.productName,
        barcode: line.barcode,
        qty: line.orderedQty - line.receivedQty,
        pickedQty: 0,
        unitCost: line.unitCost,
        salePrice: line.salePrice,
        lineTotal: roundMoney(line.unitCost * (line.orderedQty - line.receivedQty)),
      });
    }

    const created = await insertOperation(tx, operation, lines);
    return created;
  });
}

/* ------------------------------------------------------------------ */
/* Приход                                                              */
/* ------------------------------------------------------------------ */

export async function createReceiptDraft(
  db: SqlDriver,
  partner = "Прямой приход",
): Promise<OperationWithLines> {
  return db.transaction(async (tx) => {
    const number = await allocateNumber(tx, "nextOperationNumber", NUMBER_PREFIX.receipt);
    const now = todayIso();
    return insertOperation(
      tx,
      {
        id: uid(),
        number,
        kind: "receipt",
        status: "draft",
        orderId: null,
        parentId: null,
        partner,
        note: "Приемка без заказа",
        totalQty: 0,
        totalAmount: 0,
        createdAt: now,
        updatedAt: now,
        completedAt: null,
      },
      [],
    );
  });
}

/** Сканирование/добавление товара в документ прихода. */
export async function addProductToReceipt(
  db: SqlDriver,
  operationId: string,
  productId: string,
  qty = 1,
): Promise<OperationWithLines> {
  const operation = await getOperation(db, operationId);
  if (!operation) throw new Error("Приход не найден");
  if (operation.kind !== "receipt") throw new Error("Операция не является приходом");
  if (operation.status === "done") throw new Error("Приход уже проведён");

  const product = await getProduct(db, productId);
  if (!product) throw new Error("Товар не найден");

  const existing = operation.lines.find((line) => line.productId === productId);
  if (existing) {
    await updateOperationLine(db, {
      ...existing,
      qty: existing.qty + qty,
      lineTotal: roundMoney(existing.unitCost * (existing.qty + qty)),
    });
  } else {
    await insertOperationLine(db, {
      id: uid(),
      operationId,
      productId,
      productName: product.name,
      barcode: product.barcode,
      qty,
      pickedQty: 0,
      unitCost: product.unitCost,
      salePrice: product.salePrice,
      lineTotal: roundMoney(product.unitCost * qty),
    });
    await recalcOperationTotals(db, operationId);
  }

  const saved = await getOperation(db, operationId);
  if (!saved) throw new Error("Приход не найден");
  return saved;
}

export async function setReceiptLineQty(
  db: SqlDriver,
  operationId: string,
  lineId: string,
  qty: number,
): Promise<OperationWithLines> {
  const operation = await getOperation(db, operationId);
  if (!operation) throw new Error("Приход не найден");
  if (operation.status === "done") throw new Error("Приход уже проведён");
  const line = operation.lines.find((item) => item.id === lineId);
  if (!line) throw new Error("Позиция не найдена");

  if (qty <= 0) {
    await deleteOperationLine(db, lineId);
  } else {
    await updateOperationLine(db, {
      ...line,
      qty,
      lineTotal: roundMoney(line.unitCost * qty),
    });
  }

  const saved = await getOperation(db, operationId);
  if (!saved) throw new Error("Приход не найден");
  return saved;
}

/**
 * Проведение прихода: средневзвешенная себестоимость, обновление salePrice,
 * увеличение остатка, прогресс по заказу. Всё — в одной транзакции.
 */
export async function postReceipt(
  db: SqlDriver,
  operationId: string,
  settings: AppSettings,
): Promise<void> {
  const operation = await getOperation(db, operationId);
  if (!operation) throw new Error("Приход не найден");
  if (operation.status === "done") throw new Error("Приход уже проведён");
  if (!operation.lines.length) throw new Error("Добавьте хотя бы один товар");

  await db.transaction(async (tx) => {
    const now = todayIso();
    for (const line of operation.lines) {
      const product = await getProduct(tx, line.productId);
      if (!product) throw new Error(`Товар «${line.productName}» не найден`);

      const currentQty = product.stockQty;
      const currentCost = product.unitCost;
      const incomingCost = line.unitCost;
      const newQty = currentQty + line.qty;
      const newAvg =
        currentQty + line.qty <= 0
          ? 0
          : roundMoney((currentQty * currentCost + line.qty * incomingCost) / newQty);
      const newSalePrice = calcSalePrice({
        unitCost: newAvg,
        markupMultiplier: product.markupMultiplier || settings.markupMultiplier,
        roundStepUzs: settings.roundStepUzs,
      });

      await tx.run(
        `UPDATE products SET stock_qty = stock_qty + ?, unit_cost = ?, sale_price = ?, updated_at = ?
         WHERE id = ?`,
        [line.qty, newAvg, newSalePrice, now, product.id],
      );

      await tx.run("UPDATE operation_lines SET unit_cost = ?, sale_price = ?, line_total = ? WHERE id = ?", [
        incomingCost,
        newSalePrice,
        roundMoney(incomingCost * line.qty),
        line.id,
      ]);

      if (operation.orderId) {
        await tx.run(
          `UPDATE order_lines SET received_qty = MIN(ordered_qty, received_qty + ?)
           WHERE order_id = ? AND product_id = ?`,
          [line.qty, operation.orderId, product.id],
        );
      }
    }

    await recalcOperationTotals(tx, operationId);
    await setOperationStatus(tx, operationId, "done", now);

    if (operation.orderId) {
      const remaining = await tx.query(
        `SELECT COUNT(*) AS c FROM order_lines WHERE order_id = ? AND received_qty < ordered_qty`,
        [operation.orderId],
      );
      if (Number(remaining[0]?.c ?? 0) === 0) {
        await setOrderStatus(tx, operation.orderId, "received");
      }
    }
  });
}

/* ------------------------------------------------------------------ */
/* Продажа → Сборка → Отгрузка                                         */
/* ------------------------------------------------------------------ */

export interface SaleLineInput {
  productId: string;
  qty: number;
}

export async function createSale(
  db: SqlDriver,
  input: { customer: string; note?: string; lines: SaleLineInput[] },
): Promise<OperationWithLines> {
  if (!input.lines.length) throw new Error("Добавьте товары в продажу");

  return db.transaction(async (tx) => {
    const prepared: { product: Product; qty: number }[] = [];
    for (const line of input.lines) {
      const product = await getProduct(tx, line.productId);
      if (!product) throw new Error("Товар не найден");
      const free = availableQty(product.stockQty, product.reservedQty);
      if (line.qty <= 0) throw new Error("Количество должно быть больше нуля");
      if (free < line.qty) {
        throw new Error(`«${product.name}»: доступно ${free} шт., запрошено ${line.qty}`);
      }
      prepared.push({ product, qty: line.qty });
    }

    const number = await allocateNumber(tx, "nextOperationNumber", NUMBER_PREFIX.sale);
    const pickNumber = await allocateNumber(tx, "nextOperationNumber", NUMBER_PREFIX.pick);
    const now = todayIso();
    const saleId = uid();
    const customer = input.customer.trim() || "Розничный покупатель";

    const saleLines: OperationLine[] = prepared.map(({ product, qty }) => ({
      id: uid(),
      operationId: saleId,
      productId: product.id,
      productName: product.name,
      barcode: product.barcode,
      qty,
      pickedQty: 0,
      unitCost: product.unitCost,
      salePrice: product.salePrice,
      lineTotal: roundMoney(product.salePrice * qty),
    }));

    const sale = await insertOperation(
      tx,
      {
        id: saleId,
        number,
        kind: "sale",
        status: "in_progress",
        orderId: null,
        parentId: null,
        partner: customer,
        note: input.note?.trim() ?? "",
        totalQty: 0,
        totalAmount: 0,
        createdAt: now,
        updatedAt: now,
        completedAt: null,
      },
      saleLines,
    );

    for (const { product, qty } of prepared) {
      await reserveStock(tx, product.id, qty);
    }

    const pickId = uid();
    const pickLines: OperationLine[] = saleLines.map((line) => ({
      ...line,
      id: uid(),
      operationId: pickId,
    }));
    await insertOperation(
      tx,
      {
        id: pickId,
        number: pickNumber,
        kind: "pick",
        status: "in_progress",
        orderId: null,
        parentId: saleId,
        partner: customer,
        note: `Сборка по продаже ${number}`,
        totalQty: 0,
        totalAmount: 0,
        createdAt: now,
        updatedAt: now,
        completedAt: null,
      },
      pickLines,
    );

    return sale;
  });
}

/**
 * Сборка: отмечаем собранные единицы. Когда собрано всё — сборка готова,
 * продажа переходит в статус ready (готово к отгрузке).
 */
export async function updatePickProgress(
  db: SqlDriver,
  pickId: string,
  lineId: string,
  delta: number,
): Promise<void> {
  const operation = await getOperation(db, pickId);
  if (!operation) throw new Error("Операция сборки не найдена");
  if (operation.status === "done") throw new Error("Сборка уже завершена");
  const line = operation.lines.find((item) => item.id === lineId);
  if (!line) throw new Error("Позиция не найдена");

  const nextPicked = Math.min(line.qty, Math.max(0, line.pickedQty + delta));
  await db.transaction(async (tx) => {
    await tx.run("UPDATE operation_lines SET picked_qty = ? WHERE id = ?", [nextPicked, lineId]);
    await recalcOperationTotals(tx, pickId);

    const rows = await tx.query(
      "SELECT COALESCE(SUM(picked_qty), 0) AS picked, COALESCE(SUM(qty), 0) AS total FROM operation_lines WHERE operation_id = ?",
      [pickId],
    );
    const picked = Number(rows[0]?.picked ?? 0);
    const total = Number(rows[0]?.total ?? 0);
    const ready = total > 0 && picked >= total;

    await setOperationStatus(tx, pickId, ready ? "ready" : "in_progress");
    if (operation.parentId) {
      await setOperationStatus(tx, operation.parentId, ready ? "ready" : "in_progress");
    }
  });
}

export async function completePick(db: SqlDriver, pickId: string): Promise<void> {
  const operation = await getOperation(db, pickId);
  if (!operation) throw new Error("Сборка не найдена");
  const notPicked = operation.lines.some((line) => line.pickedQty < line.qty);
  if (notPicked) throw new Error("Не все позиции собраны");

  await db.transaction(async (tx) => {
    await setOperationStatus(tx, pickId, "ready");
    if (operation.parentId) await setOperationStatus(tx, operation.parentId, "ready");
  });
}

export async function createShipmentFromSale(
  db: SqlDriver,
  saleId: string,
): Promise<OperationWithLines> {
  const sale = await getOperation(db, saleId);
  if (!sale) throw new Error("Продажа не найдена");
  if (sale.kind !== "sale") throw new Error("Операция не является продажей");
  if (sale.status === "done") throw new Error("Продажа уже отгружена");
  if (sale.status !== "ready") throw new Error("Сначала завершите сборку по продаже");

  const existing = await db.query(
    `SELECT id FROM operations WHERE kind = 'shipment' AND parent_id = ? AND status IN ('draft','in_progress') LIMIT 1`,
    [saleId],
  );
  if (existing[0]) {
    const operation = await getOperation(db, String(existing[0].id));
    if (operation) return operation;
  }

  return db.transaction(async (tx) => {
    const number = await allocateNumber(tx, "nextOperationNumber", NUMBER_PREFIX.shipment);
    const shipmentId = uid();
    const now = todayIso();
    const lines: OperationLine[] = sale.lines.map((line) => ({
      id: uid(),
      operationId: shipmentId,
      productId: line.productId,
      productName: line.productName,
      barcode: line.barcode,
      qty: line.qty,
      pickedQty: 0,
      unitCost: line.unitCost,
      salePrice: line.salePrice,
      lineTotal: line.lineTotal,
    }));

    return insertOperation(
      tx,
      {
        id: shipmentId,
        number,
        kind: "shipment",
        status: "in_progress",
        orderId: null,
        parentId: saleId,
        partner: sale.partner,
        note: `Отгрузка по продаже ${sale.number}`,
        totalQty: 0,
        totalAmount: 0,
        createdAt: now,
        updatedAt: now,
        completedAt: null,
      },
      lines,
    );
  });
}

/** Проверка отгрузки сканером: +1 к проверенному количеству позиции. */
export async function verifyShipmentScan(
  db: SqlDriver,
  shipmentId: string,
  code: string,
): Promise<{ line: OperationLine; completed: boolean }> {
  const shipment = await getOperation(db, shipmentId);
  if (!shipment) throw new Error("Отгрузка не найдена");
  if (shipment.status === "done") throw new Error("Отгрузка уже проведена");

  const normalized = barcodeCandidates(code);
  const line =
    shipment.lines.find((item) => normalized.includes(normalizeBarcode(item.barcode))) ??
    shipment.lines.find((item) => item.productName.toLowerCase() === code.trim().toLowerCase());
  if (!line) throw new Error(`В отгрузке нет товара со штрихкодом ${code.trim()}`);
  if (line.pickedQty >= line.qty) throw new Error(`«${line.productName}» уже проверен полностью`);

  await db.run("UPDATE operation_lines SET picked_qty = picked_qty + 1 WHERE id = ?", [line.id]);
  const refreshed = await listOperationLines(db, shipmentId);
  return { line: refreshed.find((item) => item.id === line.id) ?? line, completed: false };
}

export async function setShipmentLinePicked(
  db: SqlDriver,
  lineId: string,
  pickedQty: number,
): Promise<void> {
  await db.run("UPDATE operation_lines SET picked_qty = ? WHERE id = ?", [pickedQty, lineId]);
}

/**
 * Отгрузка: проверка собранных позиций (включая сканер), списание остатка
 * и снятие резерва. Продажа закрывается.
 */
export async function postShipment(db: SqlDriver, shipmentId: string): Promise<void> {
  const shipment = await getOperation(db, shipmentId);
  if (!shipment) throw new Error("Отгрузка не найдена");
  if (shipment.status === "done") throw new Error("Отгрузка уже проведена");
  if (!shipment.lines.length) throw new Error("В отгрузке нет позиций");

  const notReady = shipment.lines.filter((line) => line.pickedQty < line.qty);
  if (notReady.length) {
    throw new Error(
      `Не подтверждены позиции: ${notReady.map((line) => line.productName).join(", ")}`,
    );
  }

  await db.transaction(async (tx) => {
    const now = todayIso();
    for (const line of shipment.lines) {
      const product = await getProduct(tx, line.productId);
      if (!product) throw new Error(`Товар «${line.productName}» не найден`);
      if (product.stockQty < line.qty) {
        throw new Error(`Недостаточно остатка по «${product.name}»`);
      }
      await shipStock(tx, line.productId, line.qty);
    }
    await setOperationStatus(tx, shipmentId, "done", now);
    if (shipment.parentId) {
      await setOperationStatus(tx, shipment.parentId, "done", now);
    }
  });
}

export async function cancelSale(db: SqlDriver, saleId: string): Promise<void> {
  const sale = await getOperation(db, saleId);
  if (!sale) throw new Error("Продажа не найдена");
  if (sale.status === "done") throw new Error("Проведённую продажу нельзя отменить");

  await db.transaction(async (tx) => {
    for (const line of sale.lines) {
      await tx.run(
        "UPDATE products SET reserved_qty = MAX(0, reserved_qty - ?), updated_at = ? WHERE id = ?",
        [line.qty, todayIso(), line.productId],
      );
    }
    await setOperationStatus(tx, saleId, "cancelled");
    const children = await tx.query(
      "SELECT id FROM operations WHERE parent_id = ? AND status <> 'done'",
      [saleId],
    );
    for (const child of children) {
      await setOperationStatus(tx, String(child.id), "cancelled");
    }
  });
}

export async function findProductForScan(db: SqlDriver, code: string): Promise<Product | null> {
  return findProductByCode(db, code);
}

/** Остатки по позициям заказа (для экрана прихода по заказу). */
export async function orderFulfilment(db: SqlDriver, orderId: string) {
  const lines = await listOrderLines(db, orderId);
  const total = lines.reduce((sum, line) => sum + line.orderedQty, 0);
  const received = lines.reduce((sum, line) => sum + line.receivedQty, 0);
  return { lines, total, received, percent: total ? Math.round((received / total) * 100) : 0 };
}

export async function incrementOrderLineReceived(
  db: SqlDriver,
  orderId: string,
  lineId: string,
  qty: number,
): Promise<void> {
  await addReceivedQty(db, lineId, qty);
  await recalcOrderTotals(db, orderId);
}
