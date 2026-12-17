import "package:flutter/material.dart";

import "../../domain/models.dart";
import "../../domain/pricing.dart";
import "../../state/app_store.dart";
import "../theme.dart";
import "../widgets.dart";
import "operation_screens.dart";
import "operations_screen.dart";
import "order_form_screen.dart";

class OrderDetailScreen extends StatefulWidget {
  const OrderDetailScreen({super.key, required this.orderId});

  final String orderId;

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> {
  OrderWithLines? data;
  bool loading = true;
  bool busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (loading && data == null) _load();
  }

  Future<void> _load() async {
    final store = StoreScope.of(context);
    final loaded = await store.loadOrder(widget.orderId);
    if (!mounted) return;
    setState(() {
      data = loaded ?? data;
      loading = false;
    });
  }

  Future<void> _run(Future<bool> Function() action, {String? success}) async {
    final store = StoreScope.of(context);
    setState(() => busy = true);
    final ok = await action();
    if (ok && success != null) store.showToast(success);
    await _load();
    if (!mounted) return;
    setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final order = data?.order ?? store.orders.where((item) => item.id == widget.orderId).firstOrNull;

    if (order == null) {
      return Scaffold(
        appBar: AppBar(title: const Text("Заказ")),
        body: const EmptyState(icon: Icons.search_off, title: "Заказ не найден"),
      );
    }

    final lines = data?.lines ?? const <OrderLine>[];
    final receivedQty = lines.fold<double>(0, (sum, line) => sum + line.receivedQty);
    final orderedQty = lines.fold<double>(0, (sum, line) => sum + line.orderedQty);
    final progress = orderedQty > 0 ? (receivedQty / orderedQty).clamp(0.0, 1.0) : 0.0;

    return Scaffold(
      appBar: AppBar(
        title: Text("Заказ ${order.number}"),
        actions: [
          if (order.status == OrderStatus.draft)
            IconButton(
              tooltip: "Изменить",
              onPressed: () async {
                await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderFormScreen(order: order)));
                if (mounted) await _load();
              },
              icon: const Icon(Icons.edit_outlined),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          SectionCard(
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
                            order.supplier.isEmpty ? "Поставщик не указан" : order.supplier,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            order.note.isEmpty ? "Без комментария" : order.note,
                            style: const TextStyle(fontSize: 12, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusBadge(label: orderStatusLabels[order.status]!),
                  ],
                ),
                const SizedBox(height: 16),
                _Steps(status: order.status),
                if (order.status != OrderStatus.received) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      backgroundColor: AppColors.border,
                      valueColor: const AlwaysStoppedAnimation(AppColors.accent),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    "Принято ${formatQty(receivedQty)} из ${formatQty(orderedQty)} шт.",
                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
                const SizedBox(height: 12),
                const Divider(),
                KeyValueRow(label: "Создан", value: formatDate(order.createdAt, withTime: true)),
                KeyValueRow(
                  label: "Курс / наценка",
                  value: "${formatMoney(order.fxRateToUzs)} · ×${order.markupMultiplier}",
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text("Позиции · ${lines.length}", style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          ...lines.map(
            (line) => Padding(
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
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                "${categoryShort(line.category)} · ${formatUsd(line.sourcePrice)} · "
                                "${formatWeight(line.weightKg)}",
                                style: const TextStyle(fontSize: 11, color: AppColors.muted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              "${formatQty(line.orderedQty)} шт.",
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                            Text(
                              "принято ${formatQty(line.receivedQty)}",
                              style: const TextStyle(fontSize: 11, color: AppColors.muted),
                            ),
                          ],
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
                            "себестоимость ${formatMoney(line.unitCost)} · продажа ${formatMoney(line.salePrice)}",
                            style: const TextStyle(fontSize: 11, color: AppColors.muted),
                          ),
                        ),
                        Text(
                          formatMoney(line.lineCostTotal),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          SectionCard(
            child: Column(
              children: [
                KeyValueRow(label: "Количество", value: "${formatQty(order.totalQty)} шт."),
                const Divider(height: 18),
                KeyValueRow(
                  label: "Сумма закупки",
                  value: formatMoney(order.totalCost),
                  strong: true,
                  color: AppColors.accent,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (order.status == OrderStatus.draft)
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () => _run(
                      () => store.setOrderStatus(order.id, OrderStatus.sent),
                      success: "Заказ отправлен поставщику",
                    ),
              icon: const Icon(Icons.send_outlined, size: 18),
              label: const Text("Отправить поставщику"),
            ),
          if (order.status == OrderStatus.sent)
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () => _run(
                      () => store.setOrderStatus(order.id, OrderStatus.confirmed),
                      success: "Заказ подтверждён — можно принимать товар",
                    ),
              icon: const Icon(Icons.check, size: 18),
              label: const Text("Подтвердить заказ"),
            ),
          if (order.status == OrderStatus.confirmed)
            FilledButton.icon(
              onPressed: busy ? null : () => _openReceipt(store),
              icon: const Icon(Icons.move_to_inbox_outlined, size: 18),
              label: const Text("Передать в приход"),
            ),
          if (order.status == OrderStatus.received)
            SectionCard(
              color: AppColors.greenSoft,
              child: Column(
                children: [
                  const Text(
                    "Заказ полностью принят",
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.green),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "Остатки и себестоимость обновлены при проведении прихода",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: AppColors.green.withValues(alpha: 0.75)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const OperationsScreen(initialTab: OperationsTab.receipt)),
            ),
            icon: const Icon(Icons.layers_outlined, size: 18),
            label: const Text("Все приходы"),
          ),
        ],
      ),
    );
  }

  Future<void> _openReceipt(AppStore store) async {
    setState(() => busy = true);
    final receipt = await store.createReceiptFromOrder(widget.orderId);
    if (!mounted) return;
    setState(() => busy = false);
    if (receipt == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => OperationScreen(operationId: receipt.operation.id)),
    );
    if (mounted) await _load();
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.status});

  final OrderStatus status;

  static const _steps = [
    (OrderStatus.draft, "Черновик"),
    (OrderStatus.sent, "Отправлен"),
    (OrderStatus.confirmed, "Подтверждён"),
    (OrderStatus.received, "Принят"),
  ];

  @override
  Widget build(BuildContext context) {
    final current = _steps.indexWhere((step) => step.$1 == status);
    return Row(
      children: List.generate(_steps.length, (index) {
        final done = index <= current;
        return Expanded(
          child: Column(
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: done ? AppColors.accent : const Color(0xFFF1ECE8),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: index < current
                    ? const Icon(Icons.check, size: 13, color: Colors.white)
                    : Text(
                        "${index + 1}",
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: done ? Colors.white : AppColors.muted,
                        ),
                      ),
              ),
              const SizedBox(height: 4),
              Text(
                _steps[index].$2,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: done ? AppColors.ink : AppColors.muted,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
