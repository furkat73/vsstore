import "dart:math" as math;

import "package:intl/intl.dart";

/// Тарифы по умолчанию. Меняются в «Профиль → Параметры расчёта».
const double defaultFxRateToUzs = 12750;
const double defaultLogisticsRatePerKg = 12100;
const double defaultMarkupMultiplier = 3;
const double defaultExtraCostPerUnit = 0;
const double defaultRoundStepUzs = 1000;

double toNumber(Object? value) {
  if (value == null) return 0;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString().replaceAll(",", ".")) ?? 0;
}

double roundMoney(num value) => (toNumber(value) * 100).round() / 100;

/// Округление вверх до шага. Шаг <= 0 отключает округление.
double roundUpToStep(num value, num step) {
  final safeValue = toNumber(value);
  final safeStep = toNumber(step);
  if (safeStep <= 0) return roundMoney(safeValue);
  return (safeValue / safeStep).ceil() * safeStep;
}

/// unitCost = sourcePrice * fxRate + weightKg * logisticsRatePerKg + extraCostPerUnit
double calcUnitCost({
  required num sourcePrice,
  required num fxRateToUzs,
  required num weightKg,
  required num logisticsRatePerKg,
  num extraCostPerUnit = 0,
}) {
  return roundMoney(
    toNumber(sourcePrice) * toNumber(fxRateToUzs) +
        toNumber(weightKg) * toNumber(logisticsRatePerKg) +
        toNumber(extraCostPerUnit),
  );
}

/// salePrice = ceil(unitCost * markup / step) * step
double calcSalePrice({
  required num unitCost,
  required num markupMultiplier,
  required num roundStepUzs,
}) {
  final raw = toNumber(unitCost) * toNumber(markupMultiplier);
  return roundUpToStep(raw, roundStepUzs);
}

class PriceBreakdown {
  const PriceBreakdown({
    required this.sourcePrice,
    required this.goodsCostUzs,
    required this.logisticsCostUzs,
    required this.extraCostUzs,
    required this.unitCost,
    required this.markupMultiplier,
    required this.rawSalePrice,
    required this.salePrice,
    required this.marginUzs,
    required this.marginPercent,
  });

  final double sourcePrice;
  final double goodsCostUzs;
  final double logisticsCostUzs;
  final double extraCostUzs;
  final double unitCost;
  final double markupMultiplier;
  final double rawSalePrice;
  final double salePrice;
  final double marginUzs;
  final double marginPercent;
}

PriceBreakdown priceProduct({
  num sourcePrice = 0,
  num fxRateToUzs = defaultFxRateToUzs,
  num weightKg = 0,
  num logisticsRatePerKg = defaultLogisticsRatePerKg,
  num markupMultiplier = defaultMarkupMultiplier,
  num extraCostPerUnit = defaultExtraCostPerUnit,
  num roundStepUzs = defaultRoundStepUzs,
}) {
  final price = toNumber(sourcePrice);
  final fx = toNumber(fxRateToUzs);
  final weight = toNumber(weightKg);
  final logistics = toNumber(logisticsRatePerKg);
  final markup = toNumber(markupMultiplier);
  final extra = toNumber(extraCostPerUnit);
  final step = toNumber(roundStepUzs);

  final goodsCostUzs = roundMoney(price * fx);
  final logisticsCostUzs = roundMoney(weight * logistics);
  final unitCost = roundMoney(goodsCostUzs + logisticsCostUzs + extra);
  final rawSalePrice = roundMoney(unitCost * markup);
  final salePrice = roundUpToStep(rawSalePrice, step);
  final marginUzs = roundMoney(salePrice - unitCost);

  return PriceBreakdown(
    sourcePrice: price,
    goodsCostUzs: goodsCostUzs,
    logisticsCostUzs: logisticsCostUzs,
    extraCostUzs: roundMoney(extra),
    unitCost: unitCost,
    markupMultiplier: markup,
    rawSalePrice: rawSalePrice,
    salePrice: salePrice,
    marginUzs: marginUzs,
    marginPercent: salePrice > 0 ? (marginUzs / salePrice) * 100 : 0,
  );
}

/// Средневзвешенная себестоимость при поступлении партии.
double weightedAverageCost(
  num currentQty,
  num currentUnitCost,
  num incomingQty,
  num incomingUnitCost,
) {
  final qtyA = toNumber(currentQty);
  final qtyB = toNumber(incomingQty);
  final total = qtyA + qtyB;
  if (total <= 0) return 0;
  return roundMoney((qtyA * toNumber(currentUnitCost) + qtyB * toNumber(incomingUnitCost)) / total);
}

double availableQty(num stockQty, num reservedQty) =>
    math.max(0, toNumber(stockQty) - toNumber(reservedQty));

final NumberFormat _moneyFormat = NumberFormat.decimalPattern("ru_RU");
final NumberFormat _usdFormat = NumberFormat("#,##0.00", "ru_RU");

/// «12 500 000 сум»
String formatMoney(num value, {String currency = "сум", int fractionDigits = 0}) {
  final formatted = fractionDigits > 0
      ? NumberFormat("#,##0.${"0" * fractionDigits}", "ru_RU").format(toNumber(value))
      : _moneyFormat.format(toNumber(value));
  final text = "$formatted $currency".trim();
  return text;
}

String formatUsd(num value) => "\$${_usdFormat.format(toNumber(value))}";

String formatCompact(num value) {
  final safe = toNumber(value);
  if (safe >= 1000000000) return "${(safe / 1000000000).toStringAsFixed(1)} млрд";
  if (safe >= 1000000) return "${(safe / 1000000).toStringAsFixed(1)} млн";
  if (safe >= 1000) return "${(safe / 1000).round()} тыс.";
  return _moneyFormat.format(safe);
}

String formatWeight(num value) {
  final safe = toNumber(value);
  if (safe > 0 && safe < 1) return "${(safe * 1000).round()} г";
  final fraction = safe % 1 == 0 ? 0 : 2;
  return "${safe.toStringAsFixed(fraction)} кг";
}

String formatQty(num value) => NumberFormat.decimalPattern("ru_RU").format(toNumber(value));

/// Русское склонение: pluralRu(3, ["товар", "товара", "товаров"]) → «товара».
String pluralRu(num count, List<String> forms) {
  final safe = toNumber(count).abs().truncate();
  final tail = safe % 100;
  if (tail >= 11 && tail <= 14) return forms[2];
  final last = safe % 10;
  if (last == 1) return forms[0];
  if (last >= 2 && last <= 4) return forms[1];
  return forms[2];
}

String formatDate(String? iso, {bool withTime = false}) {
  if (iso == null || iso.isEmpty) return "—";
  final date = DateTime.tryParse(iso);
  if (date == null) return "—";
  final local = date.toLocal();
  final text = withTime ? DateFormat("d MMM, HH:mm", "ru_RU").format(local) : DateFormat("d MMM", "ru_RU").format(local);
  return withTime ? text.replaceFirst(",", " ·") : text;
}

String todayIso() => DateTime.now().toUtc().toIso8601String();

String newId() {
  final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
  final random = math.Random().nextInt(1 << 32).toRadixString(36);
  return "$timestamp$random";
}
