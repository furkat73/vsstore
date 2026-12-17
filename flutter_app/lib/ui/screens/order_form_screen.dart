import "package:flutter/material.dart";

import "../../domain/models.dart";
import "../../domain/pricing.dart";
import "../../services/inventory_service.dart";
import "../theme.dart";
import "../widgets.dart";
import "order_detail_screen.dart";
import "products_screen.dart";

/// Черновик позиции заказа: редактируется в форме и превращается в OrderLineInput.
class _DraftLine {
  _DraftLine({
    this.productId,
    required this.productName,
    required this.category,
    required this.barcode,
    required this.sku,
    required this.qty,
    required this.sourcePrice,
    required this.weightKg,
  });

  final String? productId;
  final String productName;
  Category category;
  final String barcode;
  final String sku;
  double qty;
  double sourcePrice;
  double weightKg;

  OrderLineInput toInput() => OrderLineInput(
    productId: productId,
    productName: productName,
    category: category,
    barcode: barcode,
    sku: sku,
    orderedQty: qty,
    sourcePrice: sourcePrice,
    weightKg: weightKg,
  );
}

class OrderFormScreen extends StatefulWidget {
  const OrderFormScreen({super.key, this.order});

  /// null — создание нового заказа, иначе редактирование черновика.
  final Order? order;

  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  late final TextEditingController supplier = TextEditingController(
    text: widget.order?.supplier ?? "VS Distribution · Miami",
  );
  late final TextEditingController note = TextEditingController(text: widget.order?.note ?? "");

  final List<_DraftLine> lines = [];
  bool loading = false;
  bool saving = false;
  bool loaded = false;

  @override
  void initState() {
    super.initState();
    if (widget.order == null) {
      loaded = true;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!loaded && !loading) _loadLines();
  }

  Future<void> _loadLines() async {
    final order = widget.order;
    if (order == null) return;
    loading = true;
    final store = StoreScope.of(context);
    final saved = await store.ordersRepo.lines(store.db, order.id);
    if (!mounted) return;
    setState(() {
      lines
        ..clear()
        ..addAll(
          saved.map(
            (line) => _DraftLine(
              productId: line.productId,
              productName: line.productName,
              category: line.category,
              barcode: line.barcode,
              sku: line.sku,
              qty: line.orderedQty,
              sourcePrice: line.sourcePrice,
              weightKg: line.weightKg,
            ),
          ),
        );
      loading = false;
      loaded = true;
    });
  }

  @override
  void dispose() {
    supplier.dispose();
    note.dispose();
    super.dispose();
  }

  /// Себестоимость позиции в заказе считается по тарифам заказа.
  ({double unitCost, double salePrice, double total}) _calc(_DraftLine line) {
    final settings = StoreScope.of(context).settings;
    final unitCost = calcUnitCost(
      sourcePrice: line.sourcePrice,
      fxRateToUzs: settings.fxRateToUzs,
      weightKg: line.weightKg,
      logisticsRatePerKg: settings.logisticsRatePerKg,
      extraCostPerUnit: settings.extraCostPerUnit,
    );
    final salePrice = calcSalePrice(
      unitCost: unitCost,
      markupMultiplier: settings.markupMultiplier,
      roundStepUzs: settings.roundStepUzs,
    );
    return (
      unitCost: unitCost,
      salePrice: salePrice,
      total: roundMoney(unitCost * line.qty),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final settings = store.settings;
    final totalQty = lines.fold<double>(0, (sum, line) => sum + line.qty);
    final totalCost = lines.fold<double>(0, (sum, line) => sum + _calc(line).total);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.order == null ? "Новый заказ" : "Заказ ${widget.order!.number}"),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label("Поставщик"),
                TextField(controller: supplier, decoration: const InputDecoration(hintText: "VS Distribution · Miami")),
                const SizedBox(height: 14),
                _label("Комментарий"),
                TextField(
                  controller: note,
                  decoration: const InputDecoration(hintText: "Например: плановое пополнение на сезон"),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFBF7F4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    "Курс ${formatMoney(settings.fxRateToUzs)} · логистика "
                    "${formatMoney(settings.logisticsRatePerKg)}/кг · наценка ×${settings.markupMultiplier}",
                    style: const TextStyle(fontSize: 11, color: AppColors.muted, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(
                child: Text("Состав заказа", style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: _addCustomLine,
                child: const Text("Своя"),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  backgroundColor: AppColors.accentSoft,
                  foregroundColor: AppColors.accent,
                ),
                onPressed: _addFromCatalog,
                child: const Text("Каталог"),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (loading)
            const SectionCard(
              child: Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else if (lines.isEmpty)
            const SectionCard(
              child: EmptyState(
                icon: Icons.playlist_add,
                title: "Пока нет позиций",
                text: "Выберите товары из каталога или добавьте новую позицию вручную.",
              ),
            )
          else
            ...List.generate(lines.length, (index) => _lineCard(index)),
          const SizedBox(height: 14),
          SectionCard(
            child: Column(
              children: [
                KeyValueRow(label: "Позиций", value: "${lines.length}"),
                KeyValueRow(label: "Количество", value: "${formatQty(totalQty)} шт."),
                const Divider(height: 18),
                KeyValueRow(
                  label: "Сумма закупки",
                  value: formatMoney(totalCost),
                  strong: true,
                  color: AppColors.accent,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: saving ? null : () => Navigator.pop(context),
                  child: const Text("Отмена"),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: saving ? null : _save,
                  child: Text(saving ? "Сохраняем…" : (widget.order == null ? "Создать заказ" : "Сохранить")),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            widget.order == null
                ? "Общий вес партии: ${formatWeight(lines.fold<double>(0, (sum, line) => sum + line.weightKg * line.qty))}"
                : "Редактирование доступно только для черновика",
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _lineCard(int index) {
    final line = lines[index];
    final computed = _calc(line);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: SectionCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "${categoryLabel(line.category)}${line.barcode.isEmpty ? "" : " · ${line.barcode}"}",
                        style: const TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => lines.removeAt(index)),
                  icon: const Icon(Icons.close, size: 18, color: AppColors.muted),
                  tooltip: "Удалить позицию",
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _NumField(
                    label: "Кол-во",
                    value: line.qty,
                    onChanged: (value) => setState(() => line.qty = value < 0 ? 0 : value),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _NumField(
                    label: "Цена, \$",
                    value: line.sourcePrice,
                    onChanged: (value) => setState(() => line.sourcePrice = value),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _NumField(
                    label: "Вес, кг",
                    value: line.weightKg,
                    onChanged: (value) => setState(() => line.weightKg = value),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    "Себестоимость ${formatMoney(computed.unitCost)} · продажа ${formatMoney(computed.salePrice)}",
                    style: const TextStyle(fontSize: 10, color: AppColors.muted),
                  ),
                ),
                Text(
                  formatMoney(computed.total),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted)),
  );

  Future<void> _addFromCatalog() async {
    final product = await pickProduct(context, title: "Товары каталога");
    if (product == null || !mounted) return;
    setState(() {
      final index = lines.indexWhere((line) => line.productId == product.id);
      if (index >= 0) {
        lines[index].qty += 1;
      } else {
        lines.add(
          _DraftLine(
            productId: product.id,
            productName: product.name,
            category: product.category,
            barcode: product.barcode,
            sku: product.sku,
            qty: 1,
            sourcePrice: product.sourcePrice,
            weightKg: product.weightKg,
          ),
        );
      }
    });
  }

  Future<void> _addCustomLine() async {
    final created = await showModalBottomSheet<_DraftLine>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (context) => const _CustomLineSheet(),
    );
    if (created == null || !mounted) return;
    setState(() => lines.add(created));
  }

  Future<void> _save() async {
    final store = StoreScope.of(context);
    if (lines.isEmpty) {
      store.showToast("Добавьте хотя бы одну позицию");
      return;
    }
    if (lines.any((line) => line.productName.trim().isEmpty || line.qty <= 0)) {
      store.showToast("Проверьте наименования и количество");
      return;
    }

    setState(() => saving = true);
    final input = OrderInput(
      supplier: supplier.text,
      note: note.text,
      lines: lines.map((line) => line.toInput()).toList(),
    );
    final saved = widget.order == null
        ? await store.createOrder(input)
        : await store.updateOrder(widget.order!.id, input);
    if (!mounted) return;
    setState(() => saving = false);
    if (saved == null) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: saved.order.id)),
    );
  }
}

class _CustomLineSheet extends StatefulWidget {
  const _CustomLineSheet();

  @override
  State<_CustomLineSheet> createState() => _CustomLineSheetState();
}class _CustomLineSheetState extends State<_CustomLineSheet> {
  final name = TextEditingController();
  final barcode = TextEditingController();
  final qty = TextEditingController(text: "1");
  final price = TextEditingController();
  final weight = TextEditingController(text: "0.3");
  Category category = Category.perfume;

  @override
  void dispose() {
    for (final controller in [name, barcode, qty, price, weight]) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.8,
        maxChildSize: 0.95,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(4)),
              ),
            ),
            const SizedBox(height: 16),
            const Text("Новая позиция", style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            const Text("Наименование", style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 6),
            TextField(
              controller: name,
              decoration: const InputDecoration(hintText: "Например: Love Pink Body Mist"),
            ),
            const SizedBox(height: 14),
            const Text("Категория", style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 8),
            CategorySelect(value: category, onChanged: (value) => setState(() => category = value)),
            const SizedBox(height: 14),
            const Text("Штрихкод", style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 6),
            TextField(
              controller: barcode,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(hintText: "6675581000048"),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(child: _field("Кол-во", qty)),
                const SizedBox(width: 8),
                Expanded(child: _field("Цена, \$", price)),
                const SizedBox(width: 8),
                Expanded(child: _field("Вес, кг", weight)),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _submit, child: const Text("Добавить в заказ")),
          ],
        ),
      ),
    );
  }

  Widget _field(String label, TextEditingController controller) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
      const SizedBox(height: 6),
      TextField(
        controller: controller,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
      ),
    ],
  );

  void _submit() {
    if (name.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Укажите название новой позиции")));
      return;
    }
    Navigator.pop(
      context,
      _DraftLine(
        productId: null,
        productName: name.text.trim(),
        category: category,
        barcode: barcode.text.trim(),
        sku: "",
        qty: toNumber(qty.text) < 1 ? 1 : toNumber(qty.text),
        sourcePrice: toNumber(price.text),
        weightKg: toNumber(weight.text),
      ),
    );
  }
}

/// Числовое поле, которое не теряет курсор при перестроении формы.
class _NumField extends StatefulWidget {
  const _NumField({required this.label, required this.value, required this.onChanged});

  final String label;
  final double value;
  final ValueChanged<double> onChanged;

  @override
  State<_NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<_NumField> {
  late final TextEditingController controller = TextEditingController(text: _plain(widget.value));

  static String _plain(num value) => value % 1 == 0 ? value.toInt().toString() : value.toString();

  @override
  void didUpdateWidget(covariant _NumField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (toNumber(controller.text) != widget.value) {
      controller.text = _plain(widget.value);
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
        const SizedBox(height: 4),
        TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          style: const TextStyle(fontSize: 13),
          decoration: const InputDecoration(
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            border: OutlineInputBorder(),
          ),
          onChanged: (text) => widget.onChanged(toNumber(text)),
        ),
      ],
    );
  }
}
