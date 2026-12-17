import "dart:io";

import "package:flutter/foundation.dart";
import "package:sqflite/sqflite.dart";

import "../data/app_database.dart";
import "../data/mappers.dart";
import "../data/operations_repository.dart";
import "../data/orders_repository.dart";
import "../data/products_repository.dart";
import "../data/seed.dart";
import "../data/settings_repository.dart";
import "../domain/models.dart";
import "../services/backup_service.dart";
import "../services/inventory_service.dart";
import "../services/product_image_service.dart";

class AppStore extends ChangeNotifier {
  AppStore({AppDatabase? database}) : db = database ?? AppDatabase();

  final AppDatabase db;

  final ProductsRepository productsRepo = const ProductsRepository();
  final OrdersRepository ordersRepo = const OrdersRepository();
  final OperationsRepository operationsRepo = const OperationsRepository();
  final SettingsRepository settingsRepo = const SettingsRepository();

  late final InventoryService inventory = InventoryService(db);
  late final BackupService backup = BackupService(db);
  late final ProductImageService imageService = ProductImageService.forDatabase(db);

  bool loading = true;
  String? error;
  String? toast;

  AppSettings settings = defaultSettings;
  List<Product> products = const [];
  List<Order> orders = const [];
  List<Operation> operations = const [];
  List<Operation> activity = const [];
  StockSummary summary = const StockSummary(
    productCount: 0,
    stockQty: 0,
    reservedQty: 0,
    stockValue: 0,
    retailValue: 0,
  );

  Future<void> init() async {
    try {
      await db.open();
      settings = await settingsRepo.load(db);
      settings = await ensureSeedData(db, settings);
      await refresh(notify: false);
    } catch (e) {
      error = _message(e);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refresh({bool notify = true}) async {
    settings = await settingsRepo.load(db);
    products = await productsRepo.list(db);
    orders = await ordersRepo.list(db);
    operations = await operationsRepo.list(db);
    activity = await operationsRepo.activity(db);
    summary = await productsRepo.summary(db);
    if (notify) notifyListeners();
  }

  void showToast(String message) {
    toast = message;
    notifyListeners();
  }

  void clearToast() {
    toast = null;
  }

  Future<T?> guard<T>(Future<T> Function() action, {String? success}) async {
    try {
      final result = await action();
      await refresh();
      if (success != null) showToast(success);
      return result;
    } catch (e) {
      showToast(_message(e));
      return null;
    }
  }

  /* ----------------------------- Товары ----------------------------- */

  Future<Product?> createProduct(ProductInput input) =>
      guard(() => inventory.createProduct(settings, input), success: "Товар добавлен");

  Future<Product?> updateProduct(Product product, ProductInput input) {
    return guard(() async {
      final updated = await inventory.saveProduct(settings, product, input);
      if (product.imagePath.isNotEmpty && product.imagePath != updated.imagePath) {
        await imageService.deleteManaged(product.imagePath);
      }
      return updated;
    }, success: "Товар сохранён");
  }

  Future<void> deleteProduct(String productId) async {
    await guard(() async {
      final existing = await productsRepo.byId(db, productId);
      await inventory.deleteProduct(productId);
      await imageService.deleteManaged(existing?.imagePath);
    }, success: "Товар удалён");
  }

  /// Сохраняет или убирает фото товара сразу из карточки.
  Future<bool> setProductImage(Product product, String imagePath) async {
    try {
      await inventory.setProductImage(product.id, imagePath);
      if (product.imagePath.isNotEmpty && product.imagePath != imagePath) {
        await imageService.deleteManaged(product.imagePath);
      }
      await refresh();
      showToast(imagePath.isEmpty ? "Фото удалено" : "Фото сохранено");
      return true;
    } catch (e) {
      showToast(_message(e));
      return false;
    }
  }

  Future<void> bindBarcode(String productId, String barcode) async {
    await guard(() => inventory.attachBarcode(productId, barcode), success: "Штрихкод привязан");
  }

  Future<Product?> findProductForScan(String code) async {
    try {
      return await inventory.findProductForScan(code);
    } catch (e) {
      showToast(_message(e));
      return null;
    }
  }

  /* ----------------------------- Заказы ----------------------------- */

  Future<OrderWithLines?> createOrder(OrderInput input) =>
      guard(() => inventory.createOrder(settings, input), success: "Заказ создан");

  Future<OrderWithLines?> updateOrder(String orderId, OrderInput input) =>
      guard(() => inventory.updateDraftOrder(settings, orderId, input), success: "Заказ обновлён");

  Future<bool> setOrderStatus(String orderId, OrderStatus status) async {
    try {
      await inventory.changeOrderStatus(orderId, status);
      await refresh();
      return true;
    } catch (e) {
      showToast(_message(e));
      return false;
    }
  }

  Future<OperationWithLines?> createReceiptFromOrder(String orderId) async {
    try {
      final operation = await inventory.createReceiptFromOrder(orderId);
      await refresh();
      return operation;
    } catch (e) {
      showToast(_message(e));
      return null;
    }
  }

  Future<OperationWithLines?> createReceiptDraft() async {
    try {
      final operation = await inventory.createReceiptDraft();
      await refresh();
      return operation;
    } catch (e) {
      showToast(_message(e));
      return null;
    }
  }

  Future<OrderWithLines?> loadOrder(String id) => ordersRepo.byId(db, id);

  Future<OperationWithLines?> loadOperation(String id) => operationsRepo.byId(db, id);

  /* ----------------------------- Приход ----------------------------- */

  Future<OperationWithLines?> addToReceipt(String operationId, String productId, {double qty = 1}) async {
    try {
      final operation = await inventory.addProductToReceipt(operationId, productId, qty: qty);
      return operation;
    } catch (e) {
      showToast(_message(e));
      return null;
    }
  }

  Future<OperationWithLines?> setReceiptQty(String operationId, String lineId, double qty) async {
    try {
      return await inventory.setReceiptLineQty(operationId, lineId, qty);
    } catch (e) {
      showToast(_message(e));
      return null;
    }
  }

  Future<bool> postReceipt(String operationId) async {
    try {
      await inventory.postReceipt(operationId, settings);
      await refresh();
      showToast("Приход проведён");
      return true;
    } catch (e) {
      showToast(_message(e));
      return false;
    }
  }

  /* ------------------- Продажа → сборка → отгрузка ------------------- */

  Future<OperationWithLines?> createSale({
    required String customer,
    String note = "",
    required List<SaleLineInput> lines,
  }) =>
      guard(
        () => inventory.createSale(customer: customer, note: note, lines: lines),
        success: "Продажа создана",
      );

  Future<bool> updatePickProgress(String pickId, String lineId, double delta) async {
    try {
      await inventory.updatePickProgress(pickId, lineId, delta);
      await refresh();
      return true;
    } catch (e) {
      showToast(_message(e));
      return false;
    }
  }

  Future<bool> completePick(String pickId) async {
    try {
      await inventory.completePick(pickId);
      await refresh();
      return true;
    } catch (e) {
      showToast(_message(e));
      return false;
    }
  }

  Future<OperationWithLines?> createShipment(String saleId) async {
    try {
      final shipment = await inventory.createShipmentFromSale(saleId);
      await refresh();
      return shipment;
    } catch (e) {
      showToast(_message(e));
      return null;
    }
  }

  Future<bool> verifyShipmentScan(String shipmentId, String code) async {
    try {
      await inventory.verifyShipmentScan(shipmentId, code);
      await refresh();
      return true;
    } catch (e) {
      showToast(_message(e));
      return false;
    }
  }

  Future<bool> setShipmentPicked(String shipmentId, String lineId, double picked) async {
    try {
      await inventory.setShipmentLinePicked(shipmentId, lineId, picked);
      await refresh();
      return true;
    } catch (e) {
      showToast(_message(e));
      return false;
    }
  }

  Future<bool> postShipment(String shipmentId) async {
    try {
      await inventory.postShipment(shipmentId);
      await refresh();
      showToast("Отгрузка проведена");
      return true;
    } catch (e) {
      showToast(_message(e));
      return false;
    }
  }

  Future<void> cancelSale(String saleId) async {
    await guard(() => inventory.cancelSale(saleId), success: "Продажа отменена");
  }

  /* ----------------------------- Настройки ----------------------------- */

  Future<void> saveSettings(AppSettings next) async {
    await guard(() async {
      await settingsRepo.save(db, next);
      settings = next;
    }, success: "Настройки сохранены");
  }

  Future<void> resetAndSeed() async {
    try {
      await db.transaction((tx) async {
        await tx.run("DELETE FROM operation_lines");
        await tx.run("DELETE FROM operations");
        await tx.run("DELETE FROM order_lines");
        await tx.run("DELETE FROM orders");
        await tx.run("DELETE FROM products");
        await tx.run("DELETE FROM settings");
      });
      await imageService.clearAll();
      settings = defaultSettings;
      settings = await ensureSeedData(db, settings);
      await refresh();
      showToast("Демо-данные загружены");
    } catch (e) {
      showToast(_message(e));
    }
  }

  Future<void> clearDatabase() async {
    try {
      await db.transaction((tx) async {
        await tx.run("DELETE FROM operation_lines");
        await tx.run("DELETE FROM operations");
        await tx.run("DELETE FROM order_lines");
        await tx.run("DELETE FROM orders");
        await tx.run("DELETE FROM products");
      });
      await imageService.clearAll();
      await refresh();
      showToast("Каталог очищен");
    } catch (e) {
      showToast(_message(e));
    }
  }

  Future<String?> exportBackup() async {
    try {
      final payload = await backup.export();
      return await backup.saveAndShare(payload);
    } catch (e) {
      showToast(_message(e));
      return null;
    }
  }

  Future<ImportSummary?> importBackup() async {
    try {
      final text = await backup.pickBackupText();
      if (text == null) return null;
      return await importBackupText(text);
    } catch (e) {
      showToast(_message(e));
      return null;
    }
  }

  Future<ImportSummary?> importBackupText(String text) async {
    try {
      final summary = await backup.importFromText(text);
      // Файлы фото не входят в JSON-копию: если картинки с другого устройства
      // или после переустановки отсутствуют, сбрасываем путь, чтобы не было битых превью.
      final rows = await db.query("SELECT id, image_path FROM products WHERE image_path <> ''");
      for (final row in rows) {
        final path = row["image_path"]?.toString() ?? "";
        if (path.isNotEmpty && !File(path).existsSync()) {
          await db.run("UPDATE products SET image_path = '' WHERE id = ?", [row["id"]]);
        }
      }
      settings = await settingsRepo.load(db);
      await refresh();
      showToast("Импортировано товаров: ${summary.products}");
      return summary;
    } catch (e) {
      showToast(_message(e));
      return null;
    }
  }

  String _message(Object error) {
    var text = error.toString();
    if (text.startsWith("Exception: ")) text = text.substring(11);
    if (text.startsWith("DatabaseException") && text.contains("UNIQUE constraint failed: products.sku")) {
      return "Такой SKU уже используется";
    }
    return text;
  }
}

/// Для тестов: быстрый старт базы в памяти (или в файле) без UI.
Future<AppStore> createTestStore({required DatabaseFactory factory, required String path}) async {
  final store = AppStore(database: AppDatabase(factory: factory, path: path));
  await store.init();
  return store;
}
