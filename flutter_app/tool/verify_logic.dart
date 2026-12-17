// Ручная проверка чистой логики (цены, склонения, штрихкоды) без раннера flutter_test.
// Машина нестабильна: компилятор flutter_test падает, поэтому дублируем проверки здесь.
import "dart:io";

import "package:intl/date_symbol_data_local.dart";
import "package:victoria_inventory/domain/barcode.dart";
import "package:victoria_inventory/domain/pricing.dart";

int _passed = 0;
final List<String> _failed = <String>[];

void check(String name, Object? actual, Object? expected) {
  final ok = actual == expected;
  if (ok) {
    _passed++;
  } else {
    _failed.add("$name: ожидалось <$expected>, получено <$actual>");
  }
}

void checkClose(String name, num actual, num expected, num tolerance) {
  final ok = (actual - expected).abs() <= tolerance;
  if (ok) {
    _passed++;
  } else {
    _failed.add("$name: ожидалось <$expected ± $tolerance>, получено <$actual>");
  }
}

Future<void> main() async {
  await initializeDateFormatting("ru_RU");

  // Себестоимость и цена продажи.
  check(
    "calcUnitCost",
    calcUnitCost(
      sourcePrice: 24,
      fxRateToUzs: 12750,
      weightKg: 0.45,
      logisticsRatePerKg: 12100,
      extraCostPerUnit: 0,
    ),
    311445,
  );
  check("calcSalePrice 935000",
      calcSalePrice(unitCost: 311445, markupMultiplier: 3, roundStepUzs: 1000), 935000);
  check("calcSalePrice без шага",
      calcSalePrice(unitCost: 1000, markupMultiplier: 3, roundStepUzs: 0), 3000);
  check("calcSalePrice 1001",
      calcSalePrice(unitCost: 1001, markupMultiplier: 3, roundStepUzs: 0), 3003);

  final breakdown = priceProduct(
    sourcePrice: 24,
    fxRateToUzs: 12750,
    weightKg: 0.45,
    logisticsRatePerKg: 12100,
    markupMultiplier: 3,
    roundStepUzs: 1000,
  );
  check("goodsCostUzs", breakdown.goodsCostUzs, 306000);
  check("logisticsCostUzs", breakdown.logisticsCostUzs, 5445);
  check("unitCost", breakdown.unitCost, 311445);
  check("salePrice", breakdown.salePrice, 935000);
  check("marginUzs", breakdown.marginUzs, 623555);
  checkClose("marginPercent", breakdown.marginPercent, 66.69, 0.01);

  check("weightedAverageCost", weightedAverageCost(10, 100000, 5, 130000), 110000);
  check("weightedAverageCost 0", weightedAverageCost(0, 0, 0, 0), 0);
  check("availableQty", availableQty(10, 4), 6);
  check("availableQty в минус", availableQty(2, 5), 0);

  check("toNumber запятая", toNumber("12,5"), 12.5);
  check("toNumber пусто", toNumber(""), 0);
  check("toNumber null", toNumber(null), 0);
  check("toNumber число", toNumber(7), 7);

  // Форматирование.
  final forms = ["товар", "товара", "товаров"];
  check("pluralRu 1", pluralRu(1, forms), "товар");
  check("pluralRu 3", pluralRu(3, forms), "товара");
  check("pluralRu 5", pluralRu(5, forms), "товаров");
  check("pluralRu 11", pluralRu(11, forms), "товаров");
  check("pluralRu 21", pluralRu(21, forms), "товар");
  check("pluralRu 112", pluralRu(112, forms), "товаров");

  check("formatWeight 450 г", formatWeight(0.45), "450 г");
  check("formatWeight 2 кг", formatWeight(2), "2 кг");
  check("formatWeight 1.25 кг", formatWeight(1.25), "1.25 кг");

  check(
    "formatQty (разделитель тысяч)",
    RegExp(r"^1\s234$").hasMatch(formatQty(1234)),
    true,
  );
  check("formatMoney содержит 935", formatMoney(935000).contains("935"), true);
  check("formatUsd содержит 24,50", formatUsd(24.5).contains("24,50"), true);

  check("formatDate null", formatDate(null), "—");
  check("formatDate пусто", formatDate(""), "—");
  check("formatDate мусор", formatDate("не дата"), "—");
  check("formatDate дата", formatDate("2026-01-15T10:30:00.000Z") != "—", true);

  // Штрихкоды.
  check("normalize пробелы", normalizeBarcode(" 0800074212817 "), "0800074212817");
  check("normalize дефисы", normalizeBarcode("0-80007-42128-17"), "0800074212817");
  check("normalize пусто", normalizeBarcode(""), "");
  check("normalize null", normalizeBarcode(null), "");
  check("normalize нечисловой", normalizeBarcode("VS-001"), "VS-001");

  final fromEan = barcodeCandidates("0800074212817");
  check("candidates EAN содержит себя", fromEan.contains("0800074212817"), true);
  check("candidates EAN содержит UPC-A", fromEan.contains("800074212817"), true);

  final fromUpc = barcodeCandidates("800074212817");
  check("candidates UPC содержит себя", fromUpc.contains("800074212817"), true);
  check("candidates UPC содержит EAN", fromUpc.contains("0800074212817"), true);

  final seed = barcodeCandidates("0667560179432");
  check("candidates сид-код", seed.any((code) => code == "0667560179432"), true);

  stdout.writeln("Проверок пройдено: $_passed");
  if (_failed.isEmpty) {
    stdout.writeln("VERIFY_OK");
    exit(0);
  }
  stdout.writeln("Провалено: ${_failed.length}");
  for (final message in _failed) {
    stdout.writeln(" - $message");
  }
  exit(1);
}
