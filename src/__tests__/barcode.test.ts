import { describe, expect, it } from "vitest";
import { barcodeCandidates, formatBarcode, normalizeBarcode } from "../domain/barcode";
import { loadSettings } from "../db/repositories/settings";
import {
  findProductByBarcode,
  getProduct,
  listProducts,
} from "../db/repositories/products";
import { getOperation } from "../db/repositories/operations";
import { listOrders } from "../db/repositories/orders";
import { ensureSeedData } from "../db/seed";
import {
  addProductToReceipt,
  attachBarcode,
  createProduct,
  createReceiptDraft,
  createSale,
  createShipmentFromSale,
  createReceiptFromOrder,
  changeOrderStatus,
  postReceipt,
  updatePickProgress,
  verifyShipmentScan,
} from "../services/inventory";
import { freshDatabase } from "./helpers/sqljs";

/**
 * Настоящие штрихкоды с упаковок Victoria’s Secret и Bath & Body Works
 * (по фото пользователя). Все коды 13-значные, часть начинается с нуля —
 * ML Kit и сканеры часто отдают их как UPC-A (12 цифр) без ведущего нуля.
 */
const REAL_BARCODES = [
  { code: "0800074212817", name: "Gift Set · 5 fl oz", category: "skincare" as const },
  { code: "0198765372323", name: "Pajama Set · 2 pcs", category: "pajamas" as const },
  { code: "1200198043103", name: "Body Cream · $18.95", category: "skincare" as const },
  { code: "1200198043677", name: "Body Lotion · $15.95", category: "skincare" as const },
  { code: "0667560179432", name: "Fragrance Mist · $25.00", category: "perfume" as const },
  { code: "0197575195795", name: "Eau de Parfum · $25.00", category: "perfume" as const },
];

describe("нормализация штрихкодов", () => {
  it("убирает пробелы, дефисы и служебные символы сканера", () => {
    expect(normalizeBarcode(" 0667560179432\r\n")).toBe("0667560179432");
    expect(normalizeBarcode("0 66756 01794 32")).toBe("0667560179432");
    expect(normalizeBarcode("0-66756-01794-32")).toBe("0667560179432");
    expect(normalizeBarcode("6675581000017\u200b")).toBe("6675581000017");
    expect(normalizeBarcode("")).toBe("");
  });

  it("считает EAN-13 с ведущим нулём и UPC-A одним товаром", () => {
    const variants = barcodeCandidates("0667560179432");
    expect(variants).toContain("0667560179432");
    expect(variants).toContain("667560179432");

    const upc = barcodeCandidates("667560179432");
    expect(upc).toContain("0667560179432");
  });

  it("отбрасывает лишние ведущие нули GTIN-14", () => {
    const variants = barcodeCandidates("000667560179432");
    expect(variants).toContain("667560179432");
    expect(variants).toContain("0667560179432");
  });

  it("форматирует UPC-A для карточки товара", () => {
    expect(formatBarcode("1200198043103")).toBe("1200198043103");
    expect(formatBarcode("667560179432")).toBe("6 67560 17943 2");
  });
});

describe("распознавание реальных штрихкодов в базе", () => {
  it("до привязки код не найден — приложение предложит создать товар или привязать код", async () => {
    const { driver } = await freshDatabase();
    await ensureSeedData(driver, await loadSettings(driver));

    for (const item of REAL_BARCODES) {
      expect(await findProductByBarcode(driver, item.code)).toBeNull();
    }
  });

  it("после создания карточки распознаёт код в любом формате сканера", async () => {
    const { driver } = await freshDatabase();
    const settings = await ensureSeedData(driver, await loadSettings(driver));

    const saved = [];
    for (const [index, item] of REAL_BARCODES.entries()) {
      saved.push(
        await createProduct(driver, settings, {
          name: item.name,
          category: item.category,
          sku: "",
          barcode: item.code,
          description: "Проверка распознавания по фото упаковки",
          sourcePrice: 18 + index,
          weightKg: 0.25 + index * 0.05,
        }),
      );
    }
    expect(saved).toHaveLength(REAL_BARCODES.length);

    for (const item of REAL_BARCODES) {
      const exact = await findProductByBarcode(driver, item.code);
      expect(exact?.name).toBe(item.name);
      expect(exact?.barcode).toBe(item.code);

      // 1) сканер вернул код с пробелами или переводом строки
      const dirty = await findProductByBarcode(driver, `${item.code}\r\n`);
      expect(dirty?.id).toBe(exact?.id);

      // 2) сканер вернул UPC-A без ведущего нуля
      if (item.code.startsWith("0")) {
        const upc = await findProductByBarcode(driver, item.code.slice(1));
        expect(upc?.id).toBe(exact?.id);

        // 3) сканер вернул GTIN-14 с лишним нулём
        const gtin14 = await findProductByBarcode(driver, `0${item.code}`);
        expect(gtin14?.id).toBe(exact?.id);
      }
    }

    expect((await listProducts(driver)).length).toBe(9 + REAL_BARCODES.length);
  });

  it("привязка кода с фото к существующему товару и защита от дублей", async () => {
    const { driver } = await freshDatabase();
    await ensureSeedData(driver, await loadSettings(driver));
    const products = await listProducts(driver);
    const target = products.find((product) => product.name === "Bare Vanilla")!;
    const pajama = products.find((product) => product.category === "pajamas")!;

    // Штрихкод с бирки пижамы привязываем к карточке Bare Vanilla (демо-сценарий «Привязать»)
    await attachBarcode(driver, target.id, "0198765372323");
    const recognized = await findProductByBarcode(driver, "0198765372323");
    expect(recognized?.id).toBe(target.id);
    expect((await getProduct(driver, target.id))?.barcode).toBe("0198765372323");

    // Тот же код нельзя привязать ко второму товару
    await expect(attachBarcode(driver, pajama.id, "198765372323")).rejects.toThrow(/уже привязан/);

    // И нельзя создать новый товар с уже занятым кодом (в том числе в варианте UPC-A)
    const settings = await loadSettings(driver);
    await expect(
      createProduct(driver, settings, {
        name: "Дубль",
        category: "skincare",
        sku: "",
        barcode: "198765372323",
        description: "",
        sourcePrice: 10,
        weightKg: 0.2,
      }),
    ).rejects.toThrow(/уже привязан/);
  });

  it("сканирование отгрузки принимает код в формате UPC-A", async () => {
    const { driver } = await freshDatabase();
    const settings = await ensureSeedData(driver, await loadSettings(driver));

    // Приход реального товара: gift set с кодом 0800074212817
    const giftSet = await createProduct(driver, settings, {
      name: "Gift Set · 5 fl oz",
      category: "skincare",
      sku: "",
      barcode: "0800074212817",
      description: "",
      sourcePrice: 24,
      weightKg: 0.45,
    });

    const receipt = await createReceiptDraft(driver, "Прямой приход");
    await addProductToReceipt(driver, receipt.id, giftSet.id, 3);
    await postReceipt(driver, receipt.id, settings);
    expect((await getProduct(driver, giftSet.id))?.stockQty).toBe(3);

    // Продажа и сборка
    const sale = await createSale(driver, {
      customer: "Тест сканера",
      lines: [{ productId: giftSet.id, qty: 1 }],
    });
    const pick = (await driver.query<{ id: string }>(
      "SELECT id FROM operations WHERE kind = 'pick' AND parent_id = ?",
      [sale.id],
    ))[0];
    const pickOperation = await getOperation(driver, pick.id);
    for (const line of pickOperation!.lines) {
      await updatePickProgress(driver, pick.id, line.id, line.qty);
    }

    const shipment = await createShipmentFromSale(driver, sale.id);
    // Камера вернула 12-значный UPC-A без ведущего нуля
    await verifyShipmentScan(driver, shipment.id, "800074212817");
    const refreshed = await getOperation(driver, shipment.id);
    expect(refreshed?.lines[0].pickedQty).toBe(1);
    expect(refreshed?.lines[0].barcode).toBe("0800074212817");

    // Заказ поставщику с реальным кодом тоже сопоставляется с карточкой
    const orders = await listOrders(driver);
    expect(orders.length).toBe(1);
    await changeOrderStatus(driver, orders[0].id, "confirmed");
    const orderReceipt = await createReceiptFromOrder(driver, orders[0].id);
    expect(orderReceipt.kind).toBe("receipt");
  });
});
