import "package:flutter/material.dart";

import "../../domain/models.dart";
import "../../domain/pricing.dart";
import "../theme.dart";
import "../widgets.dart";
import "operation_screens.dart";
import "order_detail_screen.dart";
import "order_form_screen.dart";
import "sale_form_screen.dart";
import "scanner_screen.dart";

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final pendingOrders = store.orders
        .where((order) => order.status != OrderStatus.received)
        .take(4)
        .toList();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(store.settings.companyName, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            Text(
              store.settings.warehouse,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.muted),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: () => _openSale(context),
            icon: const Icon(Icons.add_shopping_cart),
            tooltip: "Новая продажа",
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.accent,
        onRefresh: () => store.refresh(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _HeroCard(summary: store.summary),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: "Остаток на складе",
                    value: "${formatQty(store.summary.stockQty)} шт.",
                    hint: "${store.summary.productCount} ${pluralRu(store.summary.productCount, ["товар", "товара", "товаров"])}",
                    accent: AppColors.green,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatTile(
                    label: "В резерве",
                    value: "${formatQty(store.summary.reservedQty)} шт.",
                    hint: "под продажи",
                    accent: AppColors.violet,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _QuickActions(
              onSale: () => _openSale(context),
              onReceipt: () => _openReceipt(context),
              onOrder: () => _openOrderForm(context),
              onScan: () => _openScanner(context),
            ),
            const SizedBox(height: 20),
            _SectionTitle(
              title: "Заказы в работе",
              action: pendingOrders.isEmpty ? null : "Все",
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const _OrdersListPage()),
              ),
            ),
            if (pendingOrders.isEmpty)
              const SectionCard(
                child: EmptyState(
                  icon: Icons.local_shipping_outlined,
                  title: "Нет активных заказов",
                  text: "Создайте заказ поставщику, затем проведите приход.",
                ),
              )
            else
              ...pendingOrders.map(
                (order) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _OrderCard(order: order),
                ),
              ),
            const SizedBox(height: 20),
            const _SectionTitle(title: "Последние операции"),
            if (store.activity.isEmpty)
              const SectionCard(
                child: EmptyState(icon: Icons.history, title: "Операций пока нет"),
              )
            else
              SectionCard(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Column(
                  children: store.activity
                      .map(
                        (operation) => _ActivityRow(operation: operation),
                      )
                      .toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSale(BuildContext context) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const SaleFormScreen()));
  }

  Future<void> _openReceipt(BuildContext context) async {
    final store = StoreScope.of(context);
    final operation = await store.createReceiptDraft();
    if (operation == null || !context.mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => OperationScreen(operationId: operation.operation.id)),
    );
  }

  Future<void> _openOrderForm(BuildContext context) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const OrderFormScreen()));
  }

  Future<void> _openScanner(BuildContext context) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const ScannerPage()));
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.summary});

  final StockSummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2A121A), Color(0xFF5A1F31)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  "Стоимость склада",
                  style: TextStyle(color: Color(0xFFE4C3CA), fontSize: 12, letterSpacing: 0.6),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  "по себестоимости",
                  style: TextStyle(color: Color(0xFFF3DCE1), fontSize: 10),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            formatMoney(summary.stockValue),
            style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -0.8),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _HeroMetric(label: "В продаже", value: formatCompact(summary.retailValue)),
              const SizedBox(width: 24),
              _HeroMetric(label: "Позиций", value: "${summary.productCount}"),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroMetric extends StatelessWidget {
  const _HeroMetric({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFFC79FA8), fontSize: 11)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({
    required this.onSale,
    required this.onReceipt,
    required this.onOrder,
    required this.onScan,
  });

  final VoidCallback onSale;
  final VoidCallback onReceipt;
  final VoidCallback onOrder;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _QuickAction(label: "Продажа", icon: Icons.sell_outlined, color: AppColors.accent, onTap: onSale),
        const SizedBox(width: 10),
        _QuickAction(label: "Приход", icon: Icons.move_to_inbox_outlined, color: AppColors.green, onTap: onReceipt),
        const SizedBox(width: 10),
        _QuickAction(label: "Заказ", icon: Icons.note_add_outlined, color: AppColors.violet, onTap: onOrder),
        const SizedBox(width: 10),
        _QuickAction(label: "Сканер", icon: Icons.qr_code_scanner, color: AppColors.blue, onTap: onScan),
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({required this.label, required this.icon, required this.color, required this.onTap});

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 6),
              Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.action, this.onTap});

  final String title;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ),
          if (action != null)
            TextButton(onPressed: onTap, child: Text(action!, style: const TextStyle(fontSize: 13))),
        ],
      ),
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: order.id)),
      ),
      child: SectionCard(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: AppColors.violetSoft, borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.local_shipping_outlined, size: 20, color: AppColors.violet),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(order.number, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(
                    "${order.supplier.isEmpty ? "Поставщик не указан" : order.supplier} · ${formatQty(order.totalQty)} шт.",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            StatusBadge(label: orderStatusLabels[order.status]!),
          ],
        ),
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.operation});

  final Operation operation;

  @override
  Widget build(BuildContext context) {
    final icon = switch (operation.kind) {
      OperationKind.receipt => Icons.move_to_inbox_outlined,
      OperationKind.sale => Icons.sell_outlined,
      OperationKind.pick => Icons.layers_outlined,
      OperationKind.shipment => Icons.local_shipping_outlined,
    };
    final color = switch (operation.kind) {
      OperationKind.receipt => AppColors.green,
      OperationKind.sale => AppColors.accent,
      OperationKind.pick => AppColors.amber,
      OperationKind.shipment => AppColors.blue,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "${operationLabel(operation.kind)} · ${operation.number}",
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                Text(
                  "${operation.partner.isEmpty ? "Без контрагента" : operation.partner} · ${formatDate(operation.createdAt, withTime: true)}",
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatCompact(operation.totalAmount),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _OrdersListPage extends StatelessWidget {
  const _OrdersListPage();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text("Заказы")),
      body: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: store.orders.length,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) => _OrderCard(order: store.orders[index]),
      ),
    );
  }
}
