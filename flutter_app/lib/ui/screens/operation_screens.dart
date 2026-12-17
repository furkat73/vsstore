import "package:flutter/material.dart";

import "../../domain/models.dart";
import "../../domain/pricing.dart";
import "../../state/app_store.dart";
import "../theme.dart";
import "../widgets.dart";
import "order_detail_screen.dart";
import "scanner_screen.dart";

/// Экран одной операции: приход, продажа, сборка или отгрузка.
class OperationScreen extends StatefulWidget {
  const OperationScreen({super.key, required this.operationId});

  final String operationId;

  @override
  State<OperationScreen> createState() => _OperationScreenState();
}

class _OperationScreenState extends State<OperationScreen> {
  OperationWithLines? data;
  bool loading = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (loading && data == null) _load();
  }

  Future<void> _load() async {
    final store = StoreScope.of(context);
    final loaded = await store.loadOperation(widget.operationId);
    if (!mounted) return;
    setState(() {
      data = loaded ?? data;
      loading = false;
    });
  }

  Future<void> _open(String operationId) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => OperationScreen(operationId: operationId)),
    );
    if (mounted) await _load();
  }

  Future<void> _scan(ScannerMode mode) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ScannerPage(mode: mode, operationId: widget.operationId),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final operation = data;
    if (operation == null) {
      return Scaffold(
        appBar: AppBar(title: const Text("Операция")),
        body: loading
            ? const Center(child: CircularProgressIndicator(color: AppColors.accent))
            : const EmptyState(icon: Icons.search_off, title: "Операция не найдена"),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text("${operationLabel(operation.operation.kind)} ${operation.operation.number}"),
        actions: [
          if (operation.operation.kind == OperationKind.receipt &&
              operation.operation.status != OperationStatus.done)
            IconButton(
              tooltip: "Сканировать",
              onPressed: () => _scan(ScannerMode.receipt),
              icon: const Icon(Icons.qr_code_scanner),
            ),
          if (operation.operation.kind == OperationKind.shipment &&
              operation.operation.status != OperationStatus.done)
            IconButton(
              tooltip: "Сканировать",
              onPressed: () => _scan(ScannerMode.shipment),
              icon: const Icon(Icons.qr_code_scanner),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          _OperationHeader(operation: operation),
          const SizedBox(height: 14),
          switch (operation.operation.kind) {
            OperationKind.receipt => _ReceiptView(
              operation: operation,
              reload: _load,
              onScan: () => _scan(ScannerMode.receipt),
              onOpen: _open,
            ),
            OperationKind.sale => _SaleView(operation: operation, reload: _load, onOpen: _open),
            OperationKind.pick => _PickView(operation: operation, reload: _load, onOpen: _open),
            OperationKind.shipment => _ShipmentView(
              operation: operation,
              reload: _load,
              onScan: () => _scan(ScannerMode.shipment),
              onOpen: _open,
            ),
          },
        ],
      ),
    );
  }
}

class _OperationHeader extends StatelessWidget {
  const _OperationHeader({required this.operation});

  final OperationWithLines operation;

  @override
  Widget build(BuildContext context) {
    final item = operation.operation;
    return SectionCard(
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
                      item.partner.isEmpty ? operationLabel(item.kind) : item.partner,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    if (item.note.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(item.note, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(label: operationStatusLabel(item.status)),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _Meta(label: "Количество", value: "${formatQty(item.totalQty)} шт."),
              ),
              Expanded(
                child: _Meta(label: "Сумма", value: formatMoney(item.totalAmount)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            "Создана ${formatDate(item.createdAt, withTime: true)}",
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
      ),
    );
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
        Text(label, style: const TextStyle(fontSize: 10, color: AppColors.muted)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

/* ------------------------------- Приход ------------------------------- */

class _ReceiptView extends StatelessWidget {
  const _ReceiptView({
    required this.operation,
    required this.reload,
    required this.onScan,
    required this.onOpen,
  });

  final OperationWithLines operation;
  final Future<void> Function() reload;
  final VoidCallback onScan;
  final Future<void> Function(String operationId) onOpen;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final item = operation.operation;
    final done = item.status == OperationStatus.done;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: done ? null : onScan,
                icon: const Icon(Icons.qr_code_scanner, size: 18),
                label: const Text("Сканировать"),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentSoft,
                  foregroundColor: AppColors.accent,
                ),
                onPressed: done ? null : () => _addFromCatalog(context, store),
                icon: const Icon(Icons.add, size: 18),
                label: const Text("Из каталога"),
              ),
            ),
          ],
        ),
        if (item.orderId != null) ...[
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: item.orderId!)),
            ),
            child: SectionCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.violetSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.shopping_cart_outlined, size: 17, color: AppColors.violet),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text("Приход по заказу", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        Text("Открыть заказ поставщика",
                            style: TextStyle(fontSize: 11, color: AppColors.muted)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        if (operation.lines.isEmpty)
          const SectionCard(
            child: EmptyState(
              icon: Icons.move_to_inbox_outlined,
              title: "В приходе нет товаров",
              text: "Отсканируйте штрихкод или выберите товары из каталога, чтобы принять их на склад.",
            ),
          )
        else
          ...operation.lines.map((line) {
            final product = store.products.where((entry) => entry.id == line.productId).firstOrNull;
            final projected = product == null
                ? line.unitCost
                : weightedAverageCost(product.stockQty, product.unitCost, line.qty, line.unitCost);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: OperationLineRow(
                name: line.productName,
                subtitle:
                    "${line.barcode.isEmpty ? "без ШК" : line.barcode} · себестоимость ${formatMoney(line.unitCost)}",
                qty: line.qty,
                price: line.unitCost,
                right: done
                    ? Text(
                        "принято · остаток ${formatQty(product?.stockQty ?? 0)} шт.",
                        style: const TextStyle(fontSize: 11, color: AppColors.muted),
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Text(
                              "средняя после приёма ${formatMoney(projected)}",
                              style: const TextStyle(fontSize: 10, color: AppColors.muted),
                            ),
                          ),
                          QtyStepper(
                            value: line.qty,
                            onChanged: (value) => _changeQty(context, store, line, value),
                          ),
                          const SizedBox(width: 6),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: "Удалить позицию",
                            onPressed: () async {
                              await store.setReceiptQty(item.id, line.id, 0);
                              await reload();
                            },
                            icon: const Icon(Icons.delete_outline, size: 18, color: AppColors.accent),
                          ),
                        ],
                      ),
              ),
            );
          }),
        if (!done) ...[
          SectionCard(
            child: Column(
              children: [
                KeyValueRow(label: "Позиций", value: "${operation.lines.length}"),
                KeyValueRow(label: "Количество", value: "${formatQty(item.totalQty)} шт."),
                const Divider(height: 18),
                KeyValueRow(
                  label: "Сумма прихода",
                  value: formatMoney(item.totalAmount),
                  strong: true,
                  color: AppColors.accent,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: operation.lines.isEmpty ? null : () => _post(context, store),
            icon: const Icon(Icons.check, size: 18),
            label: const Text("Провести приход"),
          ),
          const SizedBox(height: 8),
          const Text(
            "Средневзвешенная себестоимость и цена продажи пересчитаются автоматически",
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10, color: AppColors.muted),
          ),
        ] else
          SectionCard(
            color: AppColors.greenSoft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.check, size: 15, color: AppColors.green),
                    const SizedBox(width: 6),
                    Text(
                      "Приход проведён",
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.green),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  "Остатки увеличены, себестоимость пересчитана по средней. Операция сохранена в SQLite.",
                  style: TextStyle(fontSize: 11, color: AppColors.green.withValues(alpha: 0.8), height: 1.4),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _addFromCatalog(BuildContext context, AppStore store) async {
    final product = await pickProduct(context, title: "Добавить товар в приход");
    if (product == null) return;
    await store.addToReceipt(operation.operation.id, product.id);
    await reload();
  }

  Future<void> _changeQty(
    BuildContext context,
    AppStore store,
    OperationLine line,
    double value,
  ) async {
    await store.setReceiptQty(operation.operation.id, line.id, value);
    await reload();
  }

  Future<void> _post(BuildContext context, AppStore store) async {
    final confirmed = await confirmAction(
      context,
      title: "Провести приход?",
      message: "Остатки будут увеличены, себестоимость пересчитана по средневзвешенной.",
      confirmLabel: "Провести",
    );
    if (!confirmed) return;
    await store.postReceipt(operation.operation.id);
    await reload();
  }
}

/* ------------------------------- Продажа ------------------------------ */

class _SaleView extends StatelessWidget {
  const _SaleView({required this.operation, required this.reload, required this.onOpen});

  final OperationWithLines operation;
  final Future<void> Function() reload;
  final Future<void> Function(String operationId) onOpen;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final item = operation.operation;

    final pick = store.operations
        .where(
          (entry) =>
              entry.kind == OperationKind.pick &&
              entry.parentId == item.id &&
              entry.status != OperationStatus.cancelled,
        )
        .firstOrNull;
    final shipment = store.operations
        .where(
          (entry) =>
              entry.kind == OperationKind.shipment &&
              entry.parentId == item.id &&
              entry.status != OperationStatus.cancelled,
        )
        .firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...operation.lines.map(
          (line) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OperationLineRow(
              name: line.productName,
              subtitle: "${line.barcode.isEmpty ? "без ШК" : line.barcode} · ${formatMoney(line.salePrice)} за шт.",
              qty: line.qty,
              price: line.salePrice,
              right: Text(
                "себестоимость ${formatMoney(line.unitCost * line.qty)}",
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        if (pick != null && item.status != OperationStatus.done && item.status != OperationStatus.cancelled) ...[
          OutlinedButton.icon(
            onPressed: () => onOpen(pick.id),
            icon: const Icon(Icons.layers_outlined, size: 18),
            label: Text(
              pick.status == OperationStatus.ready || pick.status == OperationStatus.done
                  ? "Сборка ${pick.number} завершена"
                  : "Открыть сборку ${pick.number}",
            ),
          ),
          const SizedBox(height: 10),
        ],
        if (item.status == OperationStatus.ready)
          if (shipment != null)
            FilledButton.icon(
              onPressed: () => onOpen(shipment.id),
              icon: const Icon(Icons.local_shipping_outlined, size: 18),
              label: Text("Открыть отгрузку ${shipment.number}"),
            )
          else
            FilledButton.icon(
              onPressed: () async {
                final created = await store.createShipment(item.id);
                if (created != null) await onOpen(created.operation.id);
                await reload();
              },
              icon: const Icon(Icons.local_shipping_outlined, size: 18),
              label: const Text("Создать отгрузку"),
            ),
        if (item.status == OperationStatus.inProgress && pick == null)
          SectionCard(
            color: AppColors.amberSoft,
            child: Text(
              "Задача сборки не найдена — возможно, она была удалена вместе с документом.",
              style: TextStyle(fontSize: 11, color: AppColors.amber.withValues(alpha: 0.9), height: 1.4),
            ),
          ),
        if (item.status == OperationStatus.inProgress) ...[
          const SizedBox(height: 10),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.accent),
            onPressed: () => _cancel(context, store),
            icon: const Icon(Icons.close, size: 18),
            label: const Text("Отменить продажу и снять резерв"),
          ),
        ],
        if (item.status == OperationStatus.done)
          SectionCard(
            color: AppColors.greenSoft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.check, size: 15, color: AppColors.green),
                    const SizedBox(width: 6),
                    Text(
                      "Продажа отгружена",
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.green),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  "Остаток списан, резерв снят. Проверьте движение в карточке товара.",
                  style: TextStyle(fontSize: 11, color: AppColors.green.withValues(alpha: 0.8), height: 1.4),
                ),
              ],
            ),
          ),
        if (item.status == OperationStatus.cancelled)
          const SectionCard(
            color: Color(0xFFF7F3F0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Продажа отменена", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Text(
                  "Зарезервированное количество возвращено в свободный остаток.",
                  style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.4),
                ),
              ],
            ),
          ),
        if (shipment != null && item.status != OperationStatus.done) ...[
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => onOpen(shipment.id),
            child: SectionCard(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: AppColors.blueSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.local_shipping_outlined, size: 17, color: AppColors.blue),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          "Отгрузка ${shipment.number}",
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                        const Text(
                          "Проверка сканером и списание",
                          style: TextStyle(fontSize: 11, color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _cancel(BuildContext context, AppStore store) async {
    final confirmed = await confirmAction(
      context,
      title: "Отменить продажу?",
      message: "Резерв будет снят, задача сборки отменена.",
      confirmLabel: "Отменить продажу",
    );
    if (!confirmed) return;
    await store.cancelSale(operation.operation.id);
    await reload();
  }
}

/* -------------------------------- Сборка ------------------------------ */

class _PickView extends StatelessWidget {
  const _PickView({required this.operation, required this.reload, required this.onOpen});

  final OperationWithLines operation;
  final Future<void> Function() reload;
  final Future<void> Function(String operationId) onOpen;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final item = operation.operation;
    final sale = store.operations.where((entry) => entry.id == item.parentId).firstOrNull;
    final picked = operation.lines.fold<double>(0, (sum, line) => sum + line.pickedQty);
    final done = item.status == OperationStatus.ready || item.status == OperationStatus.done;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinesProgress(current: picked, total: item.totalQty),
        const SizedBox(height: 12),
        ...operation.lines.map((line) {
          final complete = line.pickedQty >= line.qty;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OperationLineRow(
              name: line.productName,
              subtitle: "${line.barcode.isEmpty ? "без ШК" : line.barcode} · ${formatMoney(line.salePrice)}",
              qty: line.qty,
              price: line.salePrice,
              right: Row(
                children: [
                  if (complete) ...[
                    const Icon(Icons.check, size: 13, color: AppColors.green),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      "собрано ${formatQty(line.pickedQty)} из ${formatQty(line.qty)}",
                      style: const TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                  ),
                  QtyStepper(
                    value: line.pickedQty,
                    max: line.qty,
                    onChanged: (value) async {
                      await store.updatePickProgress(item.id, line.id, value - line.pickedQty);
                      await reload();
                    },
                  ),
                ],
              ),
            ),
          );
        }),
        if (!done) ...[
          const SizedBox(height: 4),
          OutlinedButton.icon(
            onPressed: () => _pickAll(context, store),
            icon: const Icon(Icons.done_all, size: 18),
            label: const Text("Отметить всё собранным"),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: picked < item.totalQty ? null : () => _finish(store),
            icon: const Icon(Icons.layers_outlined, size: 18),
            label: const Text("Завершить сборку"),
          ),
          if (picked < item.totalQty) ...[
            const SizedBox(height: 8),
            const Text(
              "Соберите все позиции, чтобы передать продажу в отгрузку",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, color: AppColors.muted),
            ),
          ],
        ],
        if (done && sale != null) ...[
          const SizedBox(height: 4),
          SectionCard(
            color: AppColors.greenSoft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.check, size: 15, color: AppColors.green),
                    const SizedBox(width: 6),
                    Text(
                      "Сборка завершена",
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.green),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  "Продажа ${sale.number} готова к отгрузке.",
                  style: TextStyle(fontSize: 11, color: AppColors.green.withValues(alpha: 0.8)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: () => onOpen(sale.id),
            icon: const Icon(Icons.sell_outlined, size: 18),
            label: Text("К продаже ${sale.number}"),
          ),
        ],
        if (sale != null) ...[
          const SizedBox(height: 10),
          Center(
            child: Text(
              "Задача для продажи ${sale.number}",
              style: const TextStyle(fontSize: 10, color: AppColors.muted),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _pickAll(BuildContext context, AppStore store) async {
    for (final line in operation.lines) {
      final remaining = line.qty - line.pickedQty;
      if (remaining > 0) {
        await store.updatePickProgress(operation.operation.id, line.id, remaining);
      }
    }
    await reload();
  }

  Future<void> _finish(AppStore store) async {
    await store.completePick(operation.operation.id);
    await reload();
  }
}

/* ------------------------------- Отгрузка ----------------------------- */

class _ShipmentView extends StatefulWidget {
  const _ShipmentView({
    required this.operation,
    required this.reload,
    required this.onScan,
    required this.onOpen,
  });

  final OperationWithLines operation;
  final Future<void> Function() reload;
  final VoidCallback onScan;
  final Future<void> Function(String operationId) onOpen;

  @override
  State<_ShipmentView> createState() => _ShipmentViewState();
}

class _ShipmentViewState extends State<_ShipmentView> {
  final TextEditingController code = TextEditingController();

  @override
  void dispose() {
    code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final item = widget.operation.operation;
    final sale = store.operations.where((entry) => entry.id == item.parentId).firstOrNull;
    final verified = widget.operation.lines.fold<double>(0, (sum, line) => sum + line.pickedQty);
    final allVerified = widget.operation.lines.every((line) => line.pickedQty >= line.qty);
    final done = item.status == OperationStatus.done;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinesProgress(current: verified, total: item.totalQty),
        if (sale != null) ...[
          const SizedBox(height: 6),
          Text(
            "Отгрузка по продаже ${sale.number}",
            style: const TextStyle(fontSize: 11, color: AppColors.muted),
          ),
        ],
        const SizedBox(height: 12),
        if (!done) ...[
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: widget.onScan,
                  icon: const Icon(Icons.qr_code_scanner, size: 18),
                  label: const Text("Сканировать"),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _verifyAll(store),
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text("Проверить всё"),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: code,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(hintText: "Ручной ввод штрихкода"),
                  onSubmitted: (value) => _check(store, value),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 52),
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  backgroundColor: AppColors.ink,
                ),
                onPressed: () => _check(store, code.text),
                child: const Text("Проверить"),
              ),
            ],
          ),
        ],
        const SizedBox(height: 14),
        ...widget.operation.lines.map((line) {
          final complete = line.pickedQty >= line.qty;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: OperationLineRow(
              name: line.productName,
              subtitle: "${line.barcode.isEmpty ? "без ШК" : line.barcode} · ${formatMoney(line.salePrice)}",
              qty: line.qty,
              price: line.salePrice,
              right: Row(
                children: [
                  if (complete) ...[
                    const Icon(Icons.check, size: 13, color: AppColors.green),
                    const SizedBox(width: 4),
                  ],
                  Expanded(
                    child: Text(
                      "проверено ${formatQty(line.pickedQty)} из ${formatQty(line.qty)}",
                      style: const TextStyle(fontSize: 11, color: AppColors.muted),
                    ),
                  ),
                  if (!done)
                    QtyStepper(
                      value: line.pickedQty,
                      max: line.qty,
                      onChanged: (value) async {
                        await store.setShipmentPicked(item.id, line.id, value);
                        await widget.reload();
                      },
                    ),
                ],
              ),
            ),
          );
        }),
        if (!done) ...[
          const SizedBox(height: 4),
          SectionCard(
            child: Column(
              children: [
                KeyValueRow(label: "Позиций", value: "${widget.operation.lines.length}"),
                KeyValueRow(label: "Количество", value: "${formatQty(item.totalQty)} шт."),
              ],
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: allVerified ? () => _post(store) : null,
            icon: const Icon(Icons.local_shipping_outlined, size: 18),
            label: const Text("Провести отгрузку"),
          ),
          if (!allVerified) ...[
            const SizedBox(height: 8),
            const Text(
              "Подтвердите каждую позицию сканером или вручную — списание защищено от ошибок",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, color: AppColors.muted),
            ),
          ],
        ] else
          SectionCard(
            color: AppColors.greenSoft,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.check, size: 15, color: AppColors.green),
                    const SizedBox(width: 6),
                    Text(
                      "Отгрузка проведена",
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.green),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  "Остаток и резерв списаны, продажа закрыта.",
                  style: TextStyle(fontSize: 11, color: AppColors.green.withValues(alpha: 0.8)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _check(AppStore store, String value) async {
    final raw = value.trim();
    if (raw.isEmpty) return;
    final ok = await store.verifyShipmentScan(widget.operation.operation.id, raw);
    if (!mounted) return;
    if (ok) code.clear();
    await widget.reload();
  }

  Future<void> _verifyAll(AppStore store) async {
    for (final line in widget.operation.lines) {
      if (line.pickedQty < line.qty) {
        await store.setShipmentPicked(widget.operation.operation.id, line.id, line.qty);
      }
    }
    await widget.reload();
  }

  Future<void> _post(AppStore store) async {
    final ok = await store.postShipment(widget.operation.operation.id);
    if (!mounted) return;
    if (ok) await widget.reload();
  }
}

/* ------------------------------- Общее -------------------------------- */

class LinesProgress extends StatelessWidget {
  const LinesProgress({super.key, required this.current, required this.total});

  final double current;
  final double total;

  @override
  Widget build(BuildContext context) {
    final percent = total > 0 ? (current / total).clamp(0.0, 1.0) : 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: percent,
            minHeight: 6,
            backgroundColor: AppColors.border,
            valueColor: AlwaysStoppedAnimation(percent >= 1 ? AppColors.green : AppColors.accent),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          "${formatQty(current)} из ${formatQty(total)} шт. · ${(percent * 100).round()}%",
          style: const TextStyle(fontSize: 11, color: AppColors.muted),
        ),
      ],
    );
  }
}

class OperationLineRow extends StatelessWidget {
  const OperationLineRow({
    super.key,
    required this.name,
    required this.qty,
    required this.price,
    this.subtitle,
    this.right,
  });

  final String name;
  final String? subtitle;
  final double qty;
  final double price;
  final Widget? right;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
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
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    "${formatQty(qty)} шт.",
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    formatMoney(price * qty),
                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ],
          ),
          if (right != null) ...[
            const SizedBox(height: 10),
            const Divider(height: 1),
            const SizedBox(height: 8),
            right!,
          ],
        ],
      ),
    );
  }
}
