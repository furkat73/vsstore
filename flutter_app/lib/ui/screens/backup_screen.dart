import "package:flutter/material.dart";

import "../../domain/pricing.dart";
import "../../services/backup_service.dart";
import "../theme.dart";
import "../widgets.dart";

class BackupScreen extends StatefulWidget {
  const BackupScreen({super.key});

  @override
  State<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends State<BackupScreen> {
  bool busy = false;
  String? lastExport;
  ImportSummary? lastImport;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text("Резервная копия")),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
        children: [
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.accentSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.insert_drive_file_outlined, size: 20, color: AppColors.accent),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text("Текущая база", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text(
                            "${store.products.length} товаров · ${store.orders.length} заказов · "
                            "${store.operations.length} операций",
                            style: const TextStyle(fontSize: 11, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      "${formatQty(store.summary.stockQty)} шт.",
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.green),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: busy ? null : _export,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: Text(busy ? "Готовим файл…" : "Экспортировать базу в JSON"),
                ),
                if (lastExport != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    lastExport!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontFamily: "monospace", fontSize: 10, color: AppColors.muted),
                  ),
                ],
                const SizedBox(height: 8),
                const Text(
                  "Файл сохраняется в папке приложения и сразу открывается системным меню «Поделиться» — "
                  "отправьте его на другой телефон.",
                  style: TextStyle(fontSize: 10, color: AppColors.muted, height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: AppColors.blueSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.restore, size: 20, color: AppColors.blue),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text("Восстановить из файла", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          SizedBox(height: 2),
                          Text(
                            "Перенос данных между телефонами",
                            style: TextStyle(fontSize: 11, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                OutlinedButton.icon(
                  onPressed: busy ? null : _import,
                  icon: const Icon(Icons.file_open_outlined, size: 18),
                  label: const Text("Выбрать JSON-файл"),
                ),
                if (lastImport != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.greenSoft,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.check, size: 13, color: AppColors.green),
                            SizedBox(width: 6),
                            Text(
                              "Импорт выполнен",
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.green),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          "Товаров: ${lastImport!.products} · заказов: ${lastImport!.orders} · "
                          "операций: ${lastImport!.operations}",
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.green.withValues(alpha: 0.85),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                const Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline, size: 12, color: AppColors.muted),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        "Импорт полностью заменяет локальную базу. Перед восстановлением сделайте "
                        "экспорт текущих данных.",
                        style: TextStyle(fontSize: 10, color: AppColors.muted, height: 1.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Формат копии", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                SizedBox(height: 4),
                Text(
                  "JSON содержит все таблицы SQLite: settings, products, orders, order_lines, operations, "
                  "operation_lines. Файл можно хранить в облаке или передать через мессенджер.",
                  style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _export() async {
    final store = StoreScope.of(context);
    setState(() => busy = true);
    final path = await store.exportBackup();
    if (!mounted) return;
    setState(() {
      busy = false;
      lastExport = path;
    });
    if (path != null) store.showToast("Копия сохранена, откройте «Поделиться»");
  }

  Future<void> _import() async {
    final store = StoreScope.of(context);
    setState(() => busy = true);
    String? text;
    try {
      text = await store.backup.pickBackupText();
    } catch (error) {
      store.showToast(error.toString().replaceFirst("Exception: ", ""));
    }
    if (!mounted) return;
    setState(() => busy = false);
    if (text == null) return;
    if (!mounted) return;
    final confirmed = await confirmAction(
      context,
      title: "Импортировать базу?",
      message: "Импорт заменит все текущие товары, заказы и операции данными из файла.",
      confirmLabel: "Импортировать",
    );
    if (!confirmed) return;
    setState(() => busy = true);
    final summary = await store.importBackupText(text);
    if (!mounted) return;
    setState(() {
      busy = false;
      lastImport = summary;
    });
  }
}
