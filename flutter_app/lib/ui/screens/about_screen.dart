import "package:flutter/material.dart";

import "../theme.dart";
import "../widgets.dart";

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("О приложении")),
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
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: AppColors.accentSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.inventory_2_outlined, size: 22, color: AppColors.accent),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            "Victoria’s Secret Inventory",
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          SizedBox(height: 2),
                          Text(
                            "Flutter · версия 1.0.0",
                            style: TextStyle(fontSize: 11, color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(),
                const SizedBox(height: 10),
                const Text(
                  "Складской учёт магазина: заказ поставщику → приход → продажа → сборка → отгрузка. "
                  "Данные хранятся локально в SQLite на устройстве, интернет не нужен.",
                  style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text("Бизнес-процессы", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                _row(Icons.note_add_outlined, "Заказ поставщику", "Черновик → отправлен → подтверждён"),
                _row(Icons.move_to_inbox_outlined, "Приход", "Сканирование ШК, средневзвешенная себестоимость"),
                _row(Icons.sell_outlined, "Продажа", "Проверка свободного остатка и резерв"),
                _row(Icons.layers_outlined, "Сборка", "Отметка собранных единиц, прогресс"),
                _row(Icons.local_shipping_outlined, "Отгрузка", "Проверка сканером, списание остатка"),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const SectionCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Технологии", style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                SizedBox(height: 6),
                Text(
                  "Flutter · Material 3 · sqflite (SQLite) · mobile_scanner (ML Kit) · share_plus · file_picker",
                  style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.6),
                ),
                SizedBox(height: 10),
                Text(
                  "Формула цены: себестоимость = цена × курс + вес × логистика + прочие расходы; "
                  "цена продажи = округление вверх до шага × наценка.",
                  style: TextStyle(fontSize: 11, color: AppColors.muted, height: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Center(
            child: Text(
              "Работает без интернета\nВсе данные — в SQLite на этом устройстве",
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10, color: AppColors.muted, height: 1.6),
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String title, String subtitle) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: AppColors.accent),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 1),
                Text(subtitle, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
