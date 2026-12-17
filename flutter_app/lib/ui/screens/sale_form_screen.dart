import "package:flutter/material.dart";

import "../../domain/models.dart";
import "../../domain/pricing.dart";
import "../../services/inventory_service.dart";
import "../theme.dart";
import "../widgets.dart";
import "operation_screens.dart";

class SaleFormScreen extends StatefulWidget {
  const SaleFormScreen({super.key, this.initialProduct});

  final Product? initialProduct;

  @override
  State<SaleFormScreen> createState() => _SaleFormScreenState();
}

class _SaleFormScreenState extends State<SaleFormScreen> {
  final TextEditingController customer = TextEditingController(text: "Розничный покупатель");
  final TextEditingController note = TextEditingController();

  final List<({Product product, double qty})> lines = [];
  bool saving = false;

  @override
  void initState() {
    super.initState();
    final product = widget.initialProduct;
    if (product != null) lines.add((product: product, qty: 1));
  }

  @override
  void dispose() {
    customer.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final total = lines.fold<double>(0, (sum, line) => sum + line.product.salePrice * line.qty);
    final totalQty = lines.fold<double>(0, (sum, line) => sum + line.qty);

    return Scaffold(
      appBar: AppBar(title: const Text("Новая продажа")),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label("Покупатель"),
                TextField(controller: customer),
                const SizedBox(height: 14),
                _label("Комментарий"),
                TextField(
                  controller: note,
                  decoration: const InputDecoration(hintText: "Доставка, самовывоз, адрес"),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              const Expanded(
                child: Text("Товары", style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 40),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  backgroundColor: AppColors.accentSoft,
                  foregroundColor: AppColors.accent,
                ),
                onPressed: _addProduct,
                child: const Text("Добавить"),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (lines.isEmpty)
            const SectionCard(
              child: EmptyState(
                icon: Icons.shopping_bag_outlined,
                title: "Корзина пуста",
                text: "Добавьте товары из каталога. Продажа проверит свободный остаток и зарезервирует его.",
              ),
            )
          else
            ...List.generate(lines.length, (index) => _lineCard(index)),
          const SizedBox(height: 6),
          SectionCard(
            child: Column(
              children: [
                KeyValueRow(label: "Позиций", value: "${lines.length}"),
                KeyValueRow(label: "Количество", value: "${formatQty(totalQty)} шт."),
                const Divider(height: 18),
                KeyValueRow(
                  label: "Сумма продажи",
                  value: formatMoney(total),
                  strong: true,
                  color: AppColors.accent,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.info_outline, size: 13, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "После создания остаток будет зарезервирован и появится задача на сборку",
                        style: const TextStyle(fontSize: 10, color: AppColors.muted),
                      ),
                    ),
                  ],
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
                  onPressed: saving || lines.isEmpty ? null : _submit,
                  child: Text(saving ? "Создаём…" : "Создать продажу"),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _lineCard(int index) {
    final line = lines[index];
    final free = line.product.availableQty;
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
                        line.product.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "свободно ${formatQty(free)} шт. · ${formatMoney(line.product.salePrice)}",
                        style: const TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: "Удалить",
                  onPressed: () => setState(() => lines.removeAt(index)),
                  icon: const Icon(Icons.close, size: 18, color: AppColors.muted),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                QtyStepper(
                  value: line.qty,
                  min: 1,
                  max: free < 1 ? 1 : free,
                  onChanged: (value) => setState(() => lines[index] = (product: line.product, qty: value)),
                ),
                const Spacer(),
                Text(
                  formatMoney(line.product.salePrice * line.qty),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            if (line.qty > free) ...[
              const SizedBox(height: 8),
              Text(
                "Недостаточно свободного остатка: доступно ${formatQty(free)} шт.",
                style: const TextStyle(fontSize: 11, color: AppColors.accent),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.muted)),
  );

  Future<void> _addProduct() async {
    final product = await pickProduct(context, title: "Добавить товар в продажу");
    if (product == null || !mounted) return;
    if (product.availableQty < 1) {
      StoreScope.of(context).showToast("«${product.name}»: нет свободного остатка");
      return;
    }
    setState(() {
      final index = lines.indexWhere((line) => line.product.id == product.id);
      if (index >= 0) {
        final current = lines[index];
        final next = (current.qty + 1).clamp(1.0, product.availableQty.toDouble());
        lines[index] = (product: current.product, qty: next.toDouble());
      } else {
        lines.add((product: product, qty: 1));
      }
    });
  }

  Future<void> _submit() async {
    final store = StoreScope.of(context);
    setState(() => saving = true);
    final sale = await store.createSale(
      customer: customer.text,
      note: note.text,
      lines: lines
          .map((line) => SaleLineInput(productId: line.product.id, qty: line.qty))
          .toList(),
    );
    if (!mounted) return;
    setState(() => saving = false);
    if (sale == null) return;
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => OperationScreen(operationId: sale.operation.id)),
    );
  }
}
