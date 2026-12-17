import "../domain/models.dart";
import "../domain/pricing.dart";
import "app_database.dart";
import "orders_repository.dart";
import "products_repository.dart";
import "settings_repository.dart";

class _SeedProduct {
  const _SeedProduct({
    required this.name,
    required this.category,
    required this.description,
    required this.sourcePrice,
    required this.weightKg,
    required this.stock,
    required this.barcode,
    required this.sku,
  });

  final String name;
  final Category category;
  final String description;
  final double sourcePrice;
  final double weightKg;
  final double stock;
  final String barcode;
  final String sku;
}

const List<_SeedProduct> _demoProducts = [
  _SeedProduct(
    name: "Bare Vanilla",
    category: Category.perfume,
    description: "Парфюмированный спрей · 250 мл",
    sourcePrice: 24,
    weightKg: 0.45,
    stock: 24,
    barcode: "6675581000017",
    sku: "VS-PRF-001",
  ),
  _SeedProduct(
    name: "Bombshell",
    category: Category.perfume,
    description: "Парфюмерная вода · 100 мл",
    sourcePrice: 58,
    weightKg: 0.35,
    stock: 8,
    barcode: "6675581000024",
    sku: "VS-PRF-002",
  ),
  _SeedProduct(
    name: "Tease",
    category: Category.perfume,
    description: "Парфюмерная вода · 50 мл",
    sourcePrice: 49,
    weightKg: 0.25,
    stock: 0,
    barcode: "6675581000031",
    sku: "VS-PRF-003",
  ),
  _SeedProduct(
    name: "Coconut Milk & Rose",
    category: Category.skincare,
    description: "Увлажняющий лосьон для тела · 236 мл",
    sourcePrice: 14.5,
    weightKg: 0.3,
    stock: 16,
    barcode: "6675582000016",
    sku: "VS-SKN-001",
  ),
  _SeedProduct(
    name: "Velvet Petals",
    category: Category.skincare,
    description: "Крем для тела · 200 мл",
    sourcePrice: 18,
    weightKg: 0.28,
    stock: 9,
    barcode: "6675582000023",
    sku: "VS-SKN-002",
  ),
  _SeedProduct(
    name: "Aqua Kiss",
    category: Category.skincare,
    description: "Гель для душа · 250 мл",
    sourcePrice: 12.9,
    weightKg: 0.32,
    stock: 3,
    barcode: "6675582000030",
    sku: "VS-SKN-003",
  ),
  _SeedProduct(
    name: "Satin Long Pajama",
    category: Category.pajamas,
    description: "Пижама · Dusty rose · размер M",
    sourcePrice: 42,
    weightKg: 0.6,
    stock: 12,
    barcode: "6675583000015",
    sku: "VS-PAJ-001",
  ),
  _SeedProduct(
    name: "Cotton Lounge Set",
    category: Category.pajamas,
    description: "Домашний костюм · Ivory · размер S",
    sourcePrice: 36,
    weightKg: 0.55,
    stock: 5,
    barcode: "6675583000022",
    sku: "VS-PAJ-002",
  ),
  _SeedProduct(
    name: "Modal Short Set",
    category: Category.pajamas,
    description: "Пижамный комплект · Black · размер L",
    sourcePrice: 32,
    weightKg: 0.4,
    stock: 2,
    barcode: "6675583000039",
    sku: "VS-PAJ-003",
  ),
];

Product _buildProduct(_SeedProduct seed, AppSettings settings) {
  final now = todayIso();
  final breakdown = priceProduct(
    sourcePrice: seed.sourcePrice,
    fxRateToUzs: settings.fxRateToUzs,
    weightKg: seed.weightKg,
    logisticsRatePerKg: settings.logisticsRatePerKg,
    markupMultiplier: settings.markupMultiplier,
    extraCostPerUnit: settings.extraCostPerUnit,
    roundStepUzs: settings.roundStepUzs,
  );
  return Product(
    id: newId(),
    name: seed.name,
    category: seed.category,
    sku: seed.sku,
    barcode: seed.barcode,
    description: seed.description,
    sourcePrice: seed.sourcePrice,
    fxRateToUzs: settings.fxRateToUzs,
    weightKg: seed.weightKg,
    logisticsRatePerKg: settings.logisticsRatePerKg,
    markupMultiplier: settings.markupMultiplier,
    extraCostPerUnit: settings.extraCostPerUnit,
    unitCost: breakdown.unitCost,
    salePrice: breakdown.salePrice,
    stockQty: seed.stock,
    reservedQty: 0,
    createdAt: now,
    updatedAt: now,
  );
}

/// Демо-данные при первом запуске: 9 товаров и один отправленный заказ,
/// который можно провести по цепочке заказ → приход → продажа.
Future<void> seedDemoData(AppDatabase db, AppSettings settings) async {
  const products = ProductsRepository();
  const orders = OrdersRepository();
  const settingsRepo = SettingsRepository();
  final now = todayIso();
  final demo = _demoProducts.map((seed) => _buildProduct(seed, settings)).toList();

  await db.transaction((tx) async {
    for (final product in demo) {
      await products.insert(tx, product);
    }

    final vanilla = demo[0];
    final lotion = demo[3];
    final orderId = newId();
    final orderNumber = "ЗК-${settings.nextOrderNumber}";

    await orders.create(
      tx,
      Order(
        id: orderId,
        number: orderNumber,
        supplier: "VS Distribution · Miami",
        status: OrderStatus.sent,
        note: "Плановое пополнение склада",
        currency: "USD",
        fxRateToUzs: settings.fxRateToUzs,
        logisticsRatePerKg: settings.logisticsRatePerKg,
        markupMultiplier: settings.markupMultiplier,
        roundStepUzs: settings.roundStepUzs,
        totalQty: 0,
        totalCost: 0,
        createdAt: now,
        updatedAt: now,
        confirmedAt: null,
        receivedAt: null,
      ),
      [
        OrderLine(
          id: newId(),
          orderId: orderId,
          productId: vanilla.id,
          productName: vanilla.name,
          category: vanilla.category,
          barcode: vanilla.barcode,
          sku: vanilla.sku,
          orderedQty: 10,
          receivedQty: 0,
          sourcePrice: vanilla.sourcePrice,
          weightKg: vanilla.weightKg,
          unitCost: vanilla.unitCost,
          salePrice: vanilla.salePrice,
          lineCostTotal: vanilla.unitCost * 10,
        ),
        OrderLine(
          id: newId(),
          orderId: orderId,
          productId: lotion.id,
          productName: lotion.name,
          category: lotion.category,
          barcode: lotion.barcode,
          sku: lotion.sku,
          orderedQty: 6,
          receivedQty: 0,
          sourcePrice: lotion.sourcePrice,
          weightKg: lotion.weightKg,
          unitCost: lotion.unitCost,
          salePrice: lotion.salePrice,
          lineCostTotal: lotion.unitCost * 6,
        ),
      ],
    );

    await settingsRepo.save(
      tx,
      settings.copyWith(seededAt: now, nextOrderNumber: settings.nextOrderNumber + 1),
    );
  });
}

/// Идемпотентный запуск демо-данных — только при самом первом открытии базы.
Future<AppSettings> ensureSeedData(AppDatabase db, AppSettings settings) async {
  if (settings.seededAt != null) return settings;
  await seedDemoData(db, settings);
  return const SettingsRepository().load(db);
}
