import "package:flutter/material.dart";

import "../../domain/barcode.dart";
import "../../domain/models.dart";
import "../../domain/pricing.dart";
import "../product_image.dart";
import "../theme.dart";
import "../widgets.dart";
import "operation_screens.dart";
import "product_form_screen.dart";
import "sale_form_screen.dart";
import "scanner_screen.dart";

class ProductDetailScreen extends StatelessWidget {
  const ProductDetailScreen({super.key, required this.productId});

  final String productId;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final product = store.products.where((item) => item.id == productId).firstOrNull;
    if (product == null) {
      return Scaffold(
        appBar: AppBar(title: const Text("Товар")),
        body: const EmptyState(icon: Icons.search_off, title: "Товар не найден"),
      );
    }

    final margin = product.salePrice - product.unitCost;
    final marginPercent = product.salePrice > 0 ? margin / product.salePrice * 100 : 0;

    return Scaffold(
      appBar: AppBar(
        title: const Text("Карточка товара"),
        actions: [
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ProductFormScreen(product: product)),
            ),
            icon: const Icon(Icons.edit_outlined),
            tooltip: "Изменить",
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 120),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ProductImageEditor(
                  imagePath: product.imagePath,
                  height: 210,
                  onTap: () => _changeImage(context, product),
                ),
                const SizedBox(height: 14),
                Text(
                  categoryLabel(product.category).toUpperCase(),
                  style: const TextStyle(fontSize: 10, letterSpacing: 1.1, color: AppColors.muted),
                ),
                const SizedBox(height: 6),
                Text(product.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, height: 1.2)),
                if (product.description.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(product.description, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                ],
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _Meta(label: "SKU", value: product.sku),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Meta(label: "Штрихкод", value: formatBarcode(product.barcode)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: Row(
              children: [
                Expanded(child: _StockCell(label: "Остаток", value: formatQty(product.stockQty))),
                _divider(),
                Expanded(child: _StockCell(label: "Резерв", value: formatQty(product.reservedQty))),
                _divider(),
                Expanded(
                  child: _StockCell(
                    label: "Свободно",
                    value: formatQty(product.availableQty),
                    color: AppColors.green,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Цена", style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                KeyValueRow(label: "Закупка", value: formatUsd(product.sourcePrice)),
                KeyValueRow(
                  label: "Курс на момент расчёта",
                  value: formatMoney(product.fxRateToUzs),
                ),
                KeyValueRow(
                  label: "Логистика (${formatWeight(product.weightKg)} × ${formatMoney(product.logisticsRatePerKg)})",
                  value: formatMoney(product.unitCost - product.sourcePrice * product.fxRateToUzs),
                ),
                const Divider(height: 18),
                KeyValueRow(label: "Себестоимость", value: formatMoney(product.unitCost), strong: true),
                KeyValueRow(
                  label: "Цена продажи",
                  value: formatMoney(product.salePrice),
                  strong: true,
                  color: AppColors.accent,
                ),
                KeyValueRow(
                  label: "Маржа",
                  value: "${formatMoney(margin)} · ${marginPercent.toStringAsFixed(0)}%",
                  color: AppColors.green,
                ),
                const SizedBox(height: 6),
                Text(
                  "Остаток по себестоимости: ${formatMoney(product.stockQty * product.unitCost)} · "
                  "в продаже: ${formatMoney(product.stockQty * product.salePrice)}",
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: product.availableQty > 0
                      ? () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => SaleFormScreen(initialProduct: product)),
                        )
                      : null,
                  icon: const Icon(Icons.sell_outlined, size: 18),
                  label: const Text("Продать"),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _receive(context, product),
                  icon: const Icon(Icons.move_to_inbox_outlined, size: 18),
                  label: const Text("Приход"),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SectionCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.qr_code_2, size: 20),
                  title: const Text("Привязать штрихкод", style: TextStyle(fontSize: 14)),
                  subtitle: Text(
                    product.barcode.isEmpty ? "Код не задан" : formatBarcode(product.barcode),
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => _bindBarcode(context, product),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: const Icon(Icons.delete_outline, size: 20, color: AppColors.accent),
                  title: const Text(
                    "Удалить товар",
                    style: TextStyle(fontSize: 14, color: AppColors.accent),
                  ),
                  onTap: () => _delete(context, product),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _divider() => Container(width: 1, height: 36, color: AppColors.border);

  Future<void> _changeImage(BuildContext context, Product product) async {
    final store = StoreScope.of(context);
    final picked = await pickProductImage(
      context,
      service: store.imageService,
      currentPath: product.imagePath,
    );
    if (picked == null) return;
    await store.setProductImage(product, picked.remove ? "" : picked.path);
  }

  Future<void> _receive(BuildContext context, Product product) async {
    final store = StoreScope.of(context);
    final operation = await store.createReceiptDraft();
    if (operation == null || !context.mounted) return;
    final updated = await store.addToReceipt(operation.operation.id, product.id);
    if (updated == null || !context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => OperationScreen(operationId: updated.operation.id)),
    );
  }

  Future<void> _bindBarcode(BuildContext context, Product product) async {
    final store = StoreScope.of(context);
    final controller = TextEditingController(text: product.barcode);
    final code = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text("Штрихкод товара"),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: "Введите или отсканируйте код"),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              final scanned = await Navigator.push<String>(
                context,
                MaterialPageRoute(builder: (_) => const ScannerPage(pickMode: true)),
              );
              if (scanned != null) controller.text = scanned;
            },
            child: const Text("Сканер"),
          ),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(100, 44)),
            onPressed: () => Navigator.pop(context, controller.text),
            child: const Text("Сохранить"),
          ),
        ],
      ),
    );
    if (code == null || code.trim().isEmpty) return;
    await store.bindBarcode(product.id, code);
  }

  Future<void> _delete(BuildContext context, Product product) async {
    final store = StoreScope.of(context);
    final confirmed = await confirmAction(
      context,
      title: "Удалить товар?",
      message: "«${product.name}» будет удалён из каталога. История операций останется.",
      confirmLabel: "Удалить",
    );
    if (!confirmed) return;
    await store.deleteProduct(product.id);
    if (context.mounted) Navigator.pop(context);
  }
}

class _Meta extends StatelessWidget {
  const _Meta({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _StockCell extends StatelessWidget {
  const _StockCell({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: color ?? AppColors.ink),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
      ],
    );
  }
}
