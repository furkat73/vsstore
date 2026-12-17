import "package:flutter/material.dart";

import "../../domain/models.dart";
import "../../domain/pricing.dart";
import "../../state/app_store.dart";
import "../theme.dart";
import "../widgets.dart";
import "operation_screens.dart";
import "order_detail_screen.dart";
import "order_form_screen.dart";
import "sale_form_screen.dart";
import "scanner_screen.dart";

enum OperationsTab { order, receipt, sale, pick, shipment }

class OperationsScreen extends StatefulWidget {
  const OperationsScreen({super.key, this.initialTab = OperationsTab.order});

  final OperationsTab initialTab;

  @override
  State<OperationsScreen> createState() => _OperationsScreenState();
}

class _OperationsScreenState extends State<OperationsScreen> {
  late OperationsTab tab = widget.initialTab;

  static const _labels = {
    OperationsTab.order: "Заказ",
    OperationsTab.receipt: "Приход",
    OperationsTab.sale: "Продажа",
    OperationsTab.pick: "Сборка",
    OperationsTab.shipment: "Отгрузка",
  };

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);

    int countFor(OperationsTab value) {
      if (value == OperationsTab.order) {
        return store.orders.where((order) => order.status != OrderStatus.received).length;
      }
      final kind = switch (value) {
        OperationsTab.receipt => OperationKind.receipt,
        OperationsTab.sale => OperationKind.sale,
        OperationsTab.pick => OperationKind.pick,
        OperationsTab.shipment => OperationKind.shipment,
        OperationsTab.order => OperationKind.receipt,
      };
      return store.operations
          .where(
            (operation) =>
                operation.kind == kind &&
                operation.status != OperationStatus.done &&
                operation.status != OperationStatus.cancelled,
          )
          .length;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text("Операции"),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => const ScannerPage()));
                  if (context.mounted) setState(() {});
                },
                icon: const Icon(Icons.qr_code_scanner, size: 16),
                label: const Text("Сканер"),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final value in OperationsTab.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text("${_labels[value]} · ${countFor(value)}"),
                      selected: tab == value,
                      onSelected: (_) => setState(() => tab = value),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _content(store)),
        ],
      ),
    );
  }

  Widget _content(AppStore store) {
    if (tab == OperationsTab.order) return _orders(store);
    return _operations(store, tab);
  }

  Widget _orders(AppStore store) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        FilledButton.icon(
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const OrderFormScreen()));
            if (context.mounted) setState(() {});
          },
          icon: const Icon(Icons.add, size: 18),
          label: const Text("Новый заказ поставщику"),
        ),
        const SizedBox(height: 12),
        if (store.orders.isEmpty)
          const SectionCard(
            child: EmptyState(
              icon: Icons.local_shipping_outlined,
              title: "Заказов пока нет",
              text: "Создайте заказ, подтвердите его и переведите в приход одной кнопкой.",
            ),
          )
        else
          ...store.orders.map(
            (order) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: order.id)),
                  );
                  if (context.mounted) setState(() {});
                },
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
                                  order.number,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  order.supplier.isEmpty ? "Поставщик не указан" : order.supplier,
                                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          StatusBadge(label: orderStatusLabels[order.status]!),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Divider(height: 1),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              "${formatQty(order.totalQty)} шт. · ${formatDate(order.createdAt)}",
                              style: const TextStyle(fontSize: 11, color: AppColors.muted),
                            ),
                          ),
                          Text(
                            formatMoney(order.totalCost),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _operations(AppStore store, OperationsTab value) {
    final kind = switch (value) {
      OperationsTab.receipt => OperationKind.receipt,
      OperationsTab.sale => OperationKind.sale,
      OperationsTab.pick => OperationKind.pick,
      OperationsTab.shipment => OperationKind.shipment,
      OperationsTab.order => OperationKind.receipt,
    };
    final list = store.operations.where((operation) => operation.kind == kind).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        if (value == OperationsTab.receipt)
          FilledButton.icon(
            onPressed: () async {
              final receipt = await store.createReceiptDraft();
              if (receipt == null || !mounted) return;
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => OperationScreen(operationId: receipt.operation.id)),
              );
              if (mounted) setState(() {});
            },
            icon: const Icon(Icons.add, size: 18),
            label: const Text("Прямой приход без заказа"),
          ),
        if (value == OperationsTab.sale)
          FilledButton.icon(
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const SaleFormScreen()));
              if (context.mounted) setState(() {});
            },
            icon: const Icon(Icons.add, size: 18),
            label: const Text("Новая продажа"),
          ),
        if (value == OperationsTab.pick || value == OperationsTab.shipment) ...[
          SectionCard(
            color: const Color(0xFFFBF7F4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  value == OperationsTab.pick ? Icons.layers_outlined : Icons.local_shipping_outlined,
                  size: 16,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    value == OperationsTab.pick
                        ? "Задачи сборки создаются автоматически при продаже."
                        : "Отгрузка доступна после завершения сборки — с проверкой сканером.",
                    style: const TextStyle(fontSize: 11, color: AppColors.muted, height: 1.4),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (value == OperationsTab.receipt || value == OperationsTab.sale) const SizedBox(height: 12),
        if (list.isEmpty)
          SectionCard(
            child: EmptyState(
              icon: switch (value) {
                OperationsTab.receipt => Icons.move_to_inbox_outlined,
                OperationsTab.sale => Icons.sell_outlined,
                OperationsTab.pick => Icons.layers_outlined,
                OperationsTab.shipment => Icons.local_shipping_outlined,
                OperationsTab.order => Icons.local_shipping_outlined,
              },
              title: switch (value) {
                OperationsTab.receipt => "Нет приходов",
                OperationsTab.sale => "Продаж пока нет",
                OperationsTab.pick => "Нечего собирать",
                OperationsTab.shipment => "Нет отгрузок",
                OperationsTab.order => "Заказов пока нет",
              },
              text: switch (value) {
                OperationsTab.receipt => "Приход создаётся из подтверждённого заказа или напрямую — со сканированием штрихкодов.",
                OperationsTab.sale => "Продажа резервирует остаток и создаёт задачу на сборку.",
                OperationsTab.pick => "Создайте продажу — задача на сборку появится здесь.",
                OperationsTab.shipment => "Начните отгрузку из готовой продажи.",
                OperationsTab.order => "Создайте заказ поставщику.",
              },
            ),
          )
        else
          ...list.map(
            (operation) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => OperationScreen(operationId: operation.id)),
                  );
                  if (context.mounted) setState(() {});
                },
                child: OperationCard(operation: operation),
              ),
            ),
          ),
      ],
    );
  }
}

class OperationCard extends StatelessWidget {
  const OperationCard({super.key, required this.operation});

  final Operation operation;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (operation.kind) {
      OperationKind.receipt => (Icons.move_to_inbox_outlined, AppColors.accent),
      OperationKind.sale => (Icons.sell_outlined, AppColors.amber),
      OperationKind.pick => (Icons.layers_outlined, AppColors.green),
      OperationKind.shipment => (Icons.local_shipping_outlined, AppColors.blue),
    };

    return SectionCard(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  operation.number,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  "${operation.partner.isEmpty ? operationLabel(operation.kind) : operation.partner} · "
                  "${formatDate(operation.createdAt)}",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
                const SizedBox(height: 3),
                Text(
                  "${formatQty(operation.totalQty)} шт. · ${formatMoney(operation.totalAmount)}",
                  style: const TextStyle(fontSize: 11, color: AppColors.ink),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          StatusBadge(label: operationStatusLabel(operation.status)),
        ],
      ),
    );
  }
}
