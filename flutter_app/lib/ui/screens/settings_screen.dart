import "package:flutter/material.dart";

import "../../domain/pricing.dart";
import "../theme.dart";
import "../widgets.dart";

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController company;
  late final TextEditingController manager;
  late final TextEditingController warehouse;
  late final TextEditingController fxRate;
  late final TextEditingController logistics;
  late final TextEditingController markup;
  late final TextEditingController extra;
  late final TextEditingController roundStep;
  bool saving = false;
  bool initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (initialized) return;
    initialized = true;
    final settings = StoreScope.of(context).settings;
    company = TextEditingController(text: settings.companyName);
    manager = TextEditingController(text: settings.managerName);
    warehouse = TextEditingController(text: settings.warehouse);
    fxRate = TextEditingController(text: _plain(settings.fxRateToUzs));
    logistics = TextEditingController(text: _plain(settings.logisticsRatePerKg));
    markup = TextEditingController(text: _plain(settings.markupMultiplier));
    extra = TextEditingController(text: _plain(settings.extraCostPerUnit));
    roundStep = TextEditingController(text: _plain(settings.roundStepUzs));
    for (final controller in [fxRate, logistics, markup, extra, roundStep]) {
      controller.addListener(() => setState(() {}));
    }
  }

  static String _plain(num value) => value % 1 == 0 ? value.toInt().toString() : value.toString();

  @override
  void dispose() {
    for (final controller in [company, manager, warehouse, fxRate, logistics, markup, extra, roundStep]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final example = priceProduct(
      sourcePrice: 24,
      fxRateToUzs: toNumber(fxRate.text),
      weightKg: 0.45,
      logisticsRatePerKg: toNumber(logistics.text),
      markupMultiplier: toNumber(markup.text),
      extraCostPerUnit: toNumber(extra.text),
      roundStepUzs: toNumber(roundStep.text),
    );

    return Scaffold(
      appBar: AppBar(title: const Text("Параметры расчёта")),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label("Компания"),
                TextField(controller: company),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: _field("Менеджер", manager, numeric: false)),
                    const SizedBox(width: 12),
                    Expanded(child: _field("Склад", warehouse, numeric: false)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text("Формула цены", style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: _field("Курс USD → UZS", fxRate)),
                    const SizedBox(width: 12),
                    Expanded(child: _field("Логистика за кг", logistics)),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: _field("Множитель наценки", markup)),
                    const SizedBox(width: 12),
                    Expanded(child: _field("Прочие расходы", extra)),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: _field("Шаг округления", roundStep)),
                    const Spacer(),
                  ],
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F4F1),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "ПРИМЕР · BARE VANILLA 250 МЛ",
                        style: TextStyle(fontSize: 9, letterSpacing: 0.8, color: AppColors.muted, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      KeyValueRow(label: "Товар \$24,00", value: formatMoney(example.goodsCostUzs)),
                      KeyValueRow(
                        label: "Логистика ${formatWeight(0.45)}",
                        value: formatMoney(example.logisticsCostUzs),
                      ),
                      KeyValueRow(label: "Себестоимость", value: formatMoney(example.unitCost)),
                      KeyValueRow(
                        label: "Цена продажи",
                        value: formatMoney(example.salePrice),
                        strong: true,
                        color: AppColors.accent,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  "Тариф применяется к новым товарам и заказам. Себестоимость уже принятого товара "
                  "пересчитывается средневзвешенно при следующем приходе.",
                  style: TextStyle(fontSize: 10, color: AppColors.muted, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: saving ? null : _save,
            child: Text(saving ? "Сохраняем…" : "Сохранить параметры"),
          ),
        ],
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted)),
  );

  Widget _field(String label, TextEditingController controller, {bool numeric = true}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _label(label),
      TextField(
        controller: controller,
        keyboardType: numeric ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      ),
    ],
  );

  Future<void> _save() async {
    final store = StoreScope.of(context);
    setState(() => saving = true);
    await store.saveSettings(
      store.settings.copyWith(
        companyName: company.text.trim().isEmpty ? store.settings.companyName : company.text.trim(),
        managerName: manager.text.trim(),
        warehouse: warehouse.text.trim(),
        fxRateToUzs: toNumber(fxRate.text) > 0 ? toNumber(fxRate.text) : store.settings.fxRateToUzs,
        logisticsRatePerKg: toNumber(logistics.text),
        markupMultiplier: toNumber(markup.text) > 0 ? toNumber(markup.text) : store.settings.markupMultiplier,
        extraCostPerUnit: toNumber(extra.text),
        roundStepUzs: toNumber(roundStep.text),
      ),
    );
    if (!mounted) return;
    setState(() => saving = false);
  }
}
