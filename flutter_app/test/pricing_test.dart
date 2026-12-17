import "package:flutter_test/flutter_test.dart";
import "package:intl/date_symbol_data_local.dart";
import "package:victoria_inventory/domain/pricing.dart";

void main() {
  setUpAll(() async {
    await initializeDateFormatting("ru_RU");
  });

  group("Себестоимость и цена продажи", () {
    test("unitCost = товар + логистика + прочие расходы", () {
      final cost = calcUnitCost(
        sourcePrice: 24,
        fxRateToUzs: 12750,
        weightKg: 0.45,
        logisticsRatePerKg: 12100,
        extraCostPerUnit: 0,
      );
      // 24 × 12 750 = 306 000; 0.45 × 12 100 = 5 445
      expect(cost, 311445);
    });

    test("salePrice округляется вверх до шага", () {
      expect(calcSalePrice(unitCost: 311445, markupMultiplier: 3, roundStepUzs: 1000), 935000);
      expect(calcSalePrice(unitCost: 1000, markupMultiplier: 3, roundStepUzs: 0), 3000);
      expect(calcSalePrice(unitCost: 1001, markupMultiplier: 3, roundStepUzs: 0), 3003);
    });

    test("priceProduct разбирает цену на составляющие", () {
      final breakdown = priceProduct(
        sourcePrice: 24,
        fxRateToUzs: 12750,
        weightKg: 0.45,
        logisticsRatePerKg: 12100,
        markupMultiplier: 3,
        roundStepUzs: 1000,
      );
      expect(breakdown.goodsCostUzs, 306000);
      expect(breakdown.logisticsCostUzs, 5445);
      expect(breakdown.unitCost, 311445);
      expect(breakdown.salePrice, 935000);
      expect(breakdown.marginUzs, 623555);
      expect(breakdown.marginPercent, closeTo(66.69, 0.01));
    });

    test("weightedAverageCost считает среднее по партиям", () {
      // 10 шт по 100 000 + 5 шт по 130 000 = 1 650 000 / 15
      expect(weightedAverageCost(10, 100000, 5, 130000), 110000);
      expect(weightedAverageCost(0, 0, 0, 0), 0);
    });

    test("availableQty не уходит в минус", () {
      expect(availableQty(10, 4), 6);
      expect(availableQty(2, 5), 0);
    });

    test("toNumber понимает запятую и строки", () {
      expect(toNumber("12,5"), 12.5);
      expect(toNumber(""), 0);
      expect(toNumber(null), 0);
      expect(toNumber(7), 7);
    });
  });

  group("Форматирование", () {
    test("pluralRu склоняет по-русски", () {
      final forms = ["товар", "товара", "товаров"];
      expect(pluralRu(1, forms), "товар");
      expect(pluralRu(3, forms), "товара");
      expect(pluralRu(5, forms), "товаров");
      expect(pluralRu(11, forms), "товаров");
      expect(pluralRu(21, forms), "товар");
      expect(pluralRu(112, forms), "товаров");
    });

    test("formatWeight переводит граммы", () {
      expect(formatWeight(0.45), "450 г");
      expect(formatWeight(2), "2 кг");
      expect(formatWeight(1.25), "1.25 кг");
    });

    test("formatQty и formatMoney используют пробелы", () {
      // Разделитель тысяч в ru_RU — неразрывный пробел, поэтому проверяем шаблоном.
      expect(formatQty(1234), matches(RegExp(r"^1\s234$")));
      expect(formatMoney(935000), contains("935"));
      expect(formatUsd(24.5), contains("24,50"));
    });

    test("formatDate переживает пустые значения", () {
      expect(formatDate(null), "—");
      expect(formatDate(""), "—");
      expect(formatDate("не дата"), "—");
      expect(formatDate("2026-01-15T10:30:00.000Z"), isNot("—"));
    });
  });
}
