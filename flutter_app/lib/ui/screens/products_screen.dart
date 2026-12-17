import "package:flutter/material.dart";

import "../../domain/models.dart";
import "../theme.dart";
import "../widgets.dart";
import "product_detail_screen.dart";
import "product_form_screen.dart";

class ProductsScreen extends StatefulWidget {
  const ProductsScreen({super.key});

  @override
  State<ProductsScreen> createState() => _ProductsScreenState();
}

class _ProductsScreenState extends State<ProductsScreen> {
  String query = "";
  Category? category;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final items = store.products.where((product) {
      final text = query.trim().toLowerCase();
      final matchesText =
          text.isEmpty ||
          product.name.toLowerCase().contains(text) ||
          product.sku.toLowerCase().contains(text) ||
          product.barcode.contains(text);
      final matchesCategory = category == null || product.category == category;
      return matchesText && matchesCategory;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text("Товары"),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Center(
              child: Text(
                "${items.length}",
                style: const TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const ProductFormScreen()),
        ),
        backgroundColor: AppColors.accent,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text("Товар"),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: "Поиск: название, SKU или штрихкод",
                prefixIcon: Icon(Icons.search, size: 20),
              ),
              onChanged: (value) => setState(() => query = value),
            ),
          ),
          SizedBox(
            height: 42,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _chip("Все", category == null, () => setState(() => category = null)),
                for (final item in Category.values)
                  _chip(categoryShort(item), category == item, () => setState(() => category = item)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: items.isEmpty
                ? const EmptyState(
                    icon: Icons.inventory_2_outlined,
                    title: "Товаров нет",
                    text: "Добавьте первый товар кнопкой «Товар».",
                  )
                : RefreshIndicator(
                    color: AppColors.accent,
                    onRefresh: () => store.refresh(),
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final product = items[index];
                        return ProductTile(
                          product: product,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => ProductDetailScreen(productId: product.id)),
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
      ),
    );
  }
}

class CategorySelect extends StatelessWidget {
  const CategorySelect({super.key, required this.value, required this.onChanged});

  final Category value;
  final ValueChanged<Category> onChanged;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        for (final item in Category.values)
          ChoiceChip(
            label: Text(categoryLabel(item)),
            selected: value == item,
            onSelected: (_) => onChanged(item),
          ),
      ],
    );
  }
}
