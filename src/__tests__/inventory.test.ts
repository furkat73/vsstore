import { beforeAll, describe, expect, it } from "vitest";
import path from "node:path";
import initSqlJs from "sql.js";
import type { SqlDriver, SqlRow, SqlValue } from "../db/driver";
import { MIGRATIONS, MIGRATIONS_TABLE_SQL } from "../db/schema";
import { loadSettings } from "../db/repositories/settings";
import { findProductByBarcode, getProduct, listProducts } from "../db/repositories/products";
import { getOrder, listOrders } from "../db/repositories/orders";
import { listOperations } from "../db/repositories/operations";
import { ensureSeedData } from "../db/seed";
import {
  buildOrderLine,
  changeOrderStatus,
  createOrder,
  createReceiptFromOrder,
  createSale,
  createShipmentFromSale,
  postReceipt,
  postShipment,
  updatePickProgress,
  verifyShipmentScan,
} from "../services/inventory";
import { exportBackup, importBackup, parseBackupFile } from "../services/backup";
import {
  calcSalePrice,
  calcUnitCost,
  formatMoney,
  priceProduct,
  roundUpToStep,
  weightedAverageCost,
} from "../domain/pricing";
import type { AppSettings } from "../domain/types";

/* ------------------------------------------------------------------ */
/* Тестовый SQLite-драйвер на sql.js (тот же SQL, что на Android)       */
/* ------------------------------------------------------------------ */

interface NodeStatement {
  bind(params: SqlValue[]): boolean;
  step(): boolean;
  getAsObject(): SqlRow;
  free(): boolean;
}

interface NodeDatabase {
  exec(sql: string): Array<{ values: unknown[][] }>;
  prepare(sql: string): NodeStatement;
  run(sql: string, params?: SqlValue[]): void;
  export(): Uint8Array;
  close(): void;
}

type SqlJsStatic = {
  Database: new (data?: Uint8Array | null) => NodeDatabase;
};

let SQL: SqlJsStatic;

function createDriver(db: NodeDatabase): SqlDriver {
  let depth = 0;
  const driver: SqlDriver = {
    backend: "web",
    async query<T = SqlRow>(sql: string, params: SqlValue[] = []): Promise<T[]> {
      const statement = db.prepare(sql);
      try {
        if (params.length) statement.bind(params);
        const rows: T[] = [];
        while (statement.step()) rows.push(statement.getAsObject() as T);
        return rows;
      } finally {
        statement.free();
      }
    },
    async run(sql: string, params: SqlValue[] = []) {
      db.run(sql, params);
      const result = db.exec("SELECT changes() AS c, last_insert_rowid() AS id");
      const row = (result[0]?.values?.[0] ?? [0, 0]) as [number, number];
      return { rowsAffected: Number(row[0]), lastId: Number(row[1]) };
    },
    async exec(sql: string) {
      db.exec(sql);
    },
    async transaction<T>(work: (tx: SqlDriver) => Promise<T>): Promise<T> {
      if (depth > 0) return work(driver);
      db.exec("BEGIN TRANSACTION");
      depth = 1;
      try {
        const result = await work(driver);
        db.exec("COMMIT");
        return result;
      } catch (error) {
        db.exec("ROLLBACK");
        throw error;
      } finally {
        depth = 0;
      }
    },
    async close() {
      db.close();
    },
  };
  return driver;
}

async function freshDatabase(): Promise<{ db: NodeDatabase; driver: SqlDriver }> {
  const db = new SQL.Database();
  db.exec(MIGRATIONS_TABLE_SQL);
  const driver = createDriver(db);
  for (const migration of MIGRATIONS) {
    for (const statement of migration.statements) await driver.exec(statement);
    await driver.run("INSERT INTO schema_migrations (version, name, applied_at) VALUES (?, ?, ?)", [
      migration.version,
      migration.name,
      new Date().toISOString(),
    ]);
  }
  return { db, driver };
}

beforeAll(async () => {
  SQL = (await initSqlJs({
    locateFile: (file: string) => path.resolve(process.cwd(), "node_modules/sql.js/dist", file),
  })) as unknown as SqlJsStatic;
});

/* ------------------------------------------------------------------ */

describe("формулы цены", () => {
  it("считает себестоимость и цену продажи", () => {
    expect(
      calcUnitCost({
        sourcePrice: 24,
        fxRateToUzs: 12750,
        weightKg: 0.45,
        logisticsRatePerKg: 12100,
      }),
    ).toBe(306000 + 5445);

    const breakdown = priceProduct({
      sourcePrice: 24,
      fxRateToUzs: 12750,
      weightKg: 0.45,
      logisticsRatePerKg: 12100,
      markupMultiplier: 3,
      extraCostPerUnit: 0,
      roundStepUzs: 1000,
    });
    expect(breakdown.unitCost).toBe(311445);
    expect(breakdown.rawSalePrice).toBe(934335);
    expect(breakdown.salePrice).toBe(935000);
    expect(breakdown.marginUzs).toBe(935000 - 311445);
  });

  it("округляет вверх до шага и отключается при шаге 0", () => {
    expect(roundUpToStep(1201, 1000)).toBe(2000);
    expect(roundUpToStep(1000, 1000)).toBe(1000);
    expect(roundUpToStep(1234.567, 0)).toBe(1234.57);
    expect(calcSalePrice({ unitCost: 500, markupMultiplier: 2.5, roundStepUzs: 100 })).toBe(1300);
  });

  it("считает средневзвешенную себестоимость", () => {
    expect(weightedAverageCost(10, 200000, 10, 300000)).toBe(250000);
    expect(weightedAverageCost(0, 0, 5, 1000)).toBe(1000);
    expect(weightedAverageCost(0, 0, 0, 0)).toBe(0);
    expect(weightedAverageCost(3, 1000, 1, 5000)).toBe(2000);
  });

  it("форматирует суммы", () => {
    expect(formatMoney(12500000)).toContain("12");
    expect(formatMoney(12500000)).toContain("сум");
  });
});

describe("бизнес-процессы в SQLite", () => {
  it("заказ → приход → продажа → сборка → отгрузка и сохранность данных", async () => {
    const { db, driver } = await freshDatabase();
    const settings: AppSettings = await ensureSeedData(driver, await loadSettings(driver));

    // 1. Стартовые демо-данные
    const products = await listProducts(driver);
    expect(products.length).toBe(9);
    const orders = await listOrders(driver);
    expect(orders.length).toBe(1);

    // 2. Подтверждение заказа поставщиком
    const order = await getOrder(driver, orders[0].id);
    expect(order?.status).toBe("sent");
    expect(order?.lines.length).toBe(2);
    await changeOrderStatus(driver, orders[0].id, "confirmed");

    // 3. Перевод в приход
    const receipt = await createReceiptFromOrder(driver, orders[0].id);
    expect(receipt.kind).toBe("receipt");
    expect(receipt.lines.length).toBe(2);
    expect(receipt.totalQty).toBe(16);

    const vanilla = await findProductByBarcode(driver, "6675581000017");
    expect(vanilla).not.toBeNull();
    const vanillaBefore = await getProduct(driver, vanilla!.id);
    expect(vanillaBefore?.stockQty).toBe(24);

    // 4. Проведение прихода: остаток и средняя себестоимость
    await postReceipt(driver, receipt.id, settings);
    const vanillaAfter = await getProduct(driver, vanilla!.id);
    expect(vanillaAfter?.stockQty).toBe(34);
    expect(vanillaAfter?.unitCost).toBe(vanillaBefore?.unitCost);
    expect(vanillaAfter?.reservedQty).toBe(0);
    expect((await getOrder(driver, orders[0].id))?.status).toBe("received");

    // 5. Продажа: резерв и задача сборки
    const sale = await createSale(driver, {
      customer: "Тестовый покупатель",
      lines: [{ productId: vanilla!.id, qty: 2 }],
    });
    expect(sale.status).toBe("in_progress");
    expect(sale.totalAmount).toBe(vanillaAfter!.salePrice * 2);

    const reserved = await getProduct(driver, vanilla!.id);
    expect(reserved?.reservedQty).toBe(2);

    const picks = await listOperations(driver, "pick");
    const pick = picks.find((item) => item.parentId === sale.id);
    expect(pick).toBeDefined();

    // 6. Нельзя продать больше свободного остатка
    await expect(
      createSale(driver, {
        customer: "Жадный покупатель",
        lines: [{ productId: vanilla!.id, qty: 999 }],
      }),
    ).rejects.toThrow(/доступно/);

    // 7. Сборка
    const pickFull = await listOperations(driver, "pick");
    const pickId = pickFull.find((item) => item.parentId === sale.id)!.id;
    const pickOp = await (async () => {
      const { getOperation } = await import("../db/repositories/operations");
      return getOperation(driver, pickId);
    })();
    for (const line of pickOp!.lines) {
      await updatePickProgress(driver, pickId, line.id, line.qty);
    }
    const saleReady = (await listOperations(driver, "sale")).find((item) => item.id === sale.id);
    expect(saleReady?.status).toBe("ready");

    // 8. Отгрузка со сканированием
    const shipment = await createShipmentFromSale(driver, sale.id);
    expect(shipment.kind).toBe("shipment");
    for (let index = 0; index < 2; index += 1) {
      await verifyShipmentScan(driver, shipment.id, "6675581000017");
    }
    await expect(verifyShipmentScan(driver, shipment.id, "6675581000017")).rejects.toThrow();

    await postShipment(driver, shipment.id);
    const vanillaShipped = await getProduct(driver, vanilla!.id);
    expect(vanillaShipped?.stockQty).toBe(32);
    expect(vanillaShipped?.reservedQty).toBe(0);

    const saleDone = (await listOperations(driver, "sale")).find((item) => item.id === sale.id);
    expect(saleDone?.status).toBe("done");
    const shipmentDone = (await listOperations(driver, "shipment")).find(
      (item) => item.id === shipment.id,
    );
    expect(shipmentDone?.status).toBe("done");

    // 9. «Перезапуск приложения»: переоткрываем файл БД
    const bytes = db.export();
    db.close();
    const reopened = new SQL.Database(bytes);
    const reopenedDriver = createDriver(reopened);
    const reopenedProducts = await listProducts(reopenedDriver);
    expect(reopenedProducts.length).toBe(9);
    const reopenedVanilla = await findProductByBarcode(reopenedDriver, "6675581000017");
    expect(reopenedVanilla?.stockQty).toBe(32);
    expect((await listOperations(reopenedDriver, "shipment"))[0].status).toBe("done");

    // 10. Экспорт и импорт JSON-копии
    const backup = await exportBackup(reopenedDriver);
    expect(backup.data.products.length).toBe(9);
    expect(backup.data.operation_lines.length).toBeGreaterThan(0);

    const json = JSON.stringify(backup);
    const parsed = parseBackupFile(json);
    expect(parsed.app).toBe("victoria-inventory");

    // Импорт в чистую базу
    const target = await freshDatabase();
    await importBackup(target.driver, json);
    const restored = await listProducts(target.driver);
    expect(restored.length).toBe(9);
    const restoredVanilla = await findProductByBarcode(target.driver, "6675581000017");
    expect(restoredVanilla?.stockQty).toBe(32);
    expect((await listOperations(target.driver)).length).toBe(
      (await listOperations(reopenedDriver)).length,
    );

    await target.driver.close();
    await reopenedDriver.close();
  });

  it("создаёт товар из позиции заказа при приёмке", async () => {
    const { driver } = await freshDatabase();
    const settings = await ensureSeedData(driver, await loadSettings(driver));

    const order = await createOrder(driver, settings, {
      supplier: "Новый поставщик",
      note: "Позиция без карточки",
      lines: [
        {
          productId: null,
          productName: "Love Pink Body Mist",
          category: "skincare",
          barcode: "6675589999991",
          sku: "",
          orderedQty: 5,
          sourcePrice: 19.5,
          weightKg: 0.33,
        },
      ],
    });

    const preview = buildOrderLine(settings, "preview", {
      productId: null,
      productName: "Love Pink Body Mist",
      category: "skincare",
      barcode: "6675589999991",
      sku: "",
      orderedQty: 5,
      sourcePrice: 19.5,
      weightKg: 0.33,
    });
    expect(order.totalCost).toBe(preview.lineCostTotal);

    await changeOrderStatus(driver, order.id, "confirmed");
    const receipt = await createReceiptFromOrder(driver, order.id);
    expect(receipt.lines.length).toBe(1);

    const created = await findProductByBarcode(driver, "6675589999991");
    expect(created).not.toBeNull();
    expect(created?.stockQty).toBe(0);

    await postReceipt(driver, receipt.id, settings);
    const stocked = await findProductByBarcode(driver, "6675589999991");
    expect(stocked?.stockQty).toBe(5);
    expect(stocked?.salePrice).toBe(preview.salePrice);
    await driver.close();
  });

  it("не создаёт приход по неподтверждённому заказу", async () => {
    const { driver } = await freshDatabase();
    await ensureSeedData(driver, await loadSettings(driver));
    const orders = await listOrders(driver);
    await expect(createReceiptFromOrder(driver, orders[0].id)).rejects.toThrow(/подтвердите/i);
    await driver.close();
  });
});
