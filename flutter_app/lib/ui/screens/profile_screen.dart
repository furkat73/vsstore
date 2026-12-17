import "package:flutter/material.dart";

import "../../domain/pricing.dart";
import "../theme.dart";
import "../widgets.dart";
import "about_screen.dart";
import "backup_screen.dart";
import "settings_screen.dart";

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool busy = false;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final settings = store.settings;
    final initials = settings.managerName
        .split(" ")
        .where((word) => word.isNotEmpty)
        .map((word) => word[0])
        .join()
        .toUpperCase();

    return Scaffold(
      appBar: AppBar(title: const Text("Профиль")),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          SectionCard(
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(color: AppColors.accentSoft, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Text(
                    initials.isEmpty ? "VS" : initials.substring(0, initials.length > 2 ? 2 : initials.length),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppColors.accent),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        settings.managerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        "Менеджер склада · ${settings.warehouse}",
                        style: const TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _stat("${store.products.length}", pluralRu(store.products.length, ["товар", "товара", "товаров"]))),
              const SizedBox(width: 8),
              Expanded(child: _stat("${store.orders.length}", pluralRu(store.orders.length, ["заказ", "заказа", "заказов"]))),
              const SizedBox(width: 8),
              Expanded(
                child: _stat(
                  "${store.operations.length}",
                  pluralRu(store.operations.length, ["операция", "операции", "операций"]),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SectionCard(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "СКЛАД",
                        style: TextStyle(fontSize: 9, letterSpacing: 1, color: AppColors.muted, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        formatMoney(store.summary.stockValue),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "${formatQty(store.summary.stockQty)} шт. · резерв ${formatQty(store.summary.reservedQty)} шт.",
                        style: const TextStyle(fontSize: 11, color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text("Розница", style: TextStyle(fontSize: 10, color: AppColors.muted)),
                    const SizedBox(height: 3),
                    Text(
                      formatMoney(store.summary.retailValue),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.accent),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text("Рабочее пространство", style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          SectionCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                _MenuRow(
                  icon: Icons.tune,
                  label: "Параметры расчёта",
                  hint:
                      "${formatMoney(settings.fxRateToUzs)} · ${formatMoney(settings.logisticsRatePerKg)}/кг",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _MenuRow(
                  icon: Icons.swap_vert,
                  label: "Экспорт и импорт базы",
                  hint: "Резервная копия в JSON",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const BackupScreen()),
                  ),
                ),
                const Divider(height: 1, indent: 16, endIndent: 16),
                _MenuRow(
                  icon: Icons.shield_outlined,
                  label: "О приложении",
                  hint: "SQLite на устройстве",
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AboutScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SectionCard(
            color: const Color(0xFFFBF7F4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                const Icon(Icons.storage_outlined, size: 16, color: AppColors.muted),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text("Нативный SQLite", style: TextStyle(fontSize: 11, color: AppColors.muted)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.greenSoft, borderRadius: BorderRadius.circular(8)),
                  child: const Text(
                    "локально",
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.green),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          OutlinedButton(
            onPressed: busy ? null : () => _reset(store.resetAndSeed),
            child: Text(busy ? "Сбрасываем…" : "Сбросить и загрузить демо-данные"),
          ),
          const SizedBox(height: 20),
          const Center(
            child: Text(
              "Victoria’s Secret Inventory · работает без интернета\nВсе данные хранятся в SQLite на этом устройстве",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, color: AppColors.muted, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stat(String value, String label) {
    return SectionCard(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Column(
        children: [
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 10, color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Future<void> _reset(Future<void> Function() reset) async {
    final confirmed = await confirmAction(
      context,
      title: "Сбросить базу?",
      message: "Текущие товары, заказы и операции будут удалены. Загрузим демо-данные заново.",
      confirmLabel: "Сбросить",
    );
    if (!confirmed) return;
    setState(() => busy = true);
    await reset();
    if (!mounted) return;
    setState(() => busy = false);
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, required this.hint, required this.onTap});

  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFF7EFEC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, size: 17, color: AppColors.accent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  Text(
                    hint,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}
