import "dart:convert";

import "../data/app_database.dart";
import "../data/operations_repository.dart";
import "../data/orders_repository.dart";
import "../data/products_repository.dart";
import "../domain/barcode.dart";
import "../domain/models.dart";
import "../domain/pricing.dart";

class ProductInput {
  const ProductInput({
    required this.name,
    required this.category,
    required this.sku,
    required this.barcode,
    required this.description,
    this.imagePath,
    required this.sourcePrice,
    required this.weightKg,
    this.fxRateToUzs,
    this.logisticsRatePerKg,
    this.markupMultiplier,
    this.extraCostPerUnit,
    this.roundStepUzs,
    this.stockQty,
  });

  final String name;
  final Category category;
  final String sku;
  final String barcode;
  final String description;

  /// Путь к фото товара. `null` — оставить текущее фото без изменений.
  final String? imagePath;
  final double sourcePrice;
  final double weightKg;
  final double? fxRateToUzs;
  final double? logisticsRatePerKg;
  final double? markupMultiplier;
  final double? extraCostPerUnit;
  final double? roundStepUzs;
  final double? stockQty;
}

class OrderLineInput {
  const OrderLineInput({
    required this.productId,
    required this.productName,
    required this.category,
    required this.barcode,
    required this.sku,
    required this.orderedQty,
    required this.sourcePrice,
    required this.weightKg,
  });

  final String? productId;
  final String productName;
  final Category category;
  final String barcode;
  final String sku;
  final double orderedQty;
  final double sourcePrice;
  final double weightKg;
}

class OrderInput {
  const OrderInput({required this.supplier, required this.note, required this.lines});

  final String supplier;
  final String note;
  final List<OrderLineInput> lines;
}

class SaleLineInput {
  const SaleLineInput({required this.productId, required this.qty});

  final String productId;
  final double qty;
}

class InventoryService {
  InventoryService(this._db);

  final AppDatabase _db;

  static const _products = ProductsRepository();
  static const _orders = OrdersRepository();
  static const _operations = OperationsRepository();

  /* ------------------------------ Товары ------------------------------ */

  PriceBreakdown productPricing(AppSettings settings, ProductInput input) => priceProduct(
    sourcePrice: input.sourcePrice,
    fxRateToUzs: input.fxRateToUzs ?? settings.fxRateToUzs,
    weightKg: input.weightKg,
    logisticsRatePerKg: input.logisticsRatePerKg ?? settings.logisticsRatePerKg,
    markupMultiplier: input.markupMultiplier ?? settings.markupMultiplier,
    extraCostPerUnit: input.extraCostPerUnit ?? settings.extraCostPerUnit,
    roundStepUzs: input.roundStepUzs ?? settings.roundStepUzs,
  );

  Future<Product> createProduct(AppSettings settings, ProductInput input) async {
    final name = input.name.trim();
    if (name.isEmpty) throw Exception("Укажите наименование товара");
    await _assertBarcodeFree(_db, input.barcode);

    final breakdown = productPricing(settings, input);
    final now = todayIso();
    final product = Product(
      id: newId(),
      name: name,
      category: input.category,
      sku: await _uniqueSku(_db, input.sku, input.category),
      barcode: normalizeBarcode(input.barcode),
      description: input.description.trim(),
      imagePath: input.imagePath ?? "",
      sourcePrice: input.sourcePrice,
      fxRateToUzs: input.fxRateToUzs ?? settings.fxRateToUzs,
      weightKg: input.weightKg,
      logisticsRatePerKg: input.logisticsRatePerKg ?? settings.logisticsRatePerKg,
      markupMultiplier: input.markupMultiplier ?? settings.markupMultiplier,
      extraCostPerUnit: input.extraCostPerUnit ?? settings.extraCostPerUnit,
      unitCost: breakdown.unitCost,
      salePrice: breakdown.salePrice,
      stockQty: (input.stockQty ?? 0).clamp(0, double.infinity),
      reservedQty: 0,
      createdAt: now,
      updatedAt: now,
    );
    await _products.insert(_db, product);
    return product;
  }

  Future<Product> saveProduct(AppSettings settings, Product product, ProductInput input) async {
    final name = input.name.trim();
    if (name.isEmpty) throw Exception("Укажите наименование товара");
    await _assertBarcodeFree(_db, input.barcode, exceptProductId: product.id);

    final breakdown = productPricing(settings, input);
    final desiredSku = input.sku.trim().isEmpty ? product.sku : input.sku.trim();
    final skuTaken = await _products.bySku(_db, desiredSku);
    final updated = product.copyWith(
      name: name,
      category: input.category,
      sku: skuTaken == null || skuTaken.id == product.id
          ? desiredSku
          : await _uniqueSku(_db, desiredSku, input.category),
      barcode: normalizeBarcode(input.barcode),
      description: input.description.trim(),
      imagePath: input.imagePath ?? product.imagePath,
      sourcePrice: input.sourcePrice,
      fxRateToUzs: input.fxRateToUzs ?? settings.fxRateToUzs,
      weightKg: input.weightKg,
      logisticsRatePerKg: input.logisticsRatePerKg ?? settings.logisticsRatePerKg,
      markupMultiplier: input.markupMultiplier ?? settings.markupMultiplier,
      extraCostPerUnit: input.extraCostPerUnit ?? settings.extraCostPerUnit,
      unitCost: breakdown.unitCost,
      salePrice: breakdown.salePrice,
      stockQty: (input.stockQty ?? product.stockQty).clamp(0, double.infinity),
      updatedAt: todayIso(),
    );
    await _products.update(_db, updated);
    return updated;
  }

  Future<void> setProductImage(String productId, String imagePath) async {
    final existing = await _products.byId(_db, productId);
    if (existing == null) throw Exception("Товар не найден");
    await _products.updateImage(_db, productId, imagePath);
  }

  Future<void> attachBarcode(String productId, String barcode) async {
    await _assertBarcodeFree(_db, barcode, exceptProductId: productId);
    await _products.bindBarcode(_db, productId, normalizeBarcode(barcode));
  }

  Future<void> deleteProduct(String productId) => _products.delete(_db, productId);

  /* ------------------------------ Заказы ------------------------------ */

  OrderLine buildOrderLine(AppSettings settings, String orderId, OrderLineInput input) {
    final unitCost = calcUnitCost(
      sourcePrice: input.sourcePrice,
      fxRateToUzs: settings.fxRateToUzs,
      weightKg: input.weightKg,
      logisticsRatePerKg: settings.logisticsRatePerKg,
      extraCostPerUnit: settings.extraCostPerUnit,
    );
    final salePrice = calcSalePrice(
      unitCost: unitCost,
      markupMultiplier: settings.markupMultiplier,
      roundStepUzs: settings.roundStepUzs,
    );
    return OrderLine(
      id: newId(),
      orderId: orderId,
      productId: input.productId,
      productName: input.productName.trim(),
      category: input.category,
      barcode: input.barcode.trim(),
      sku: input.sku.trim(),
      orderedQty: input.orderedQty.clamp(0, double.infinity),
      receivedQty: 0,
      sourcePrice: input.sourcePrice,
      weightKg: input.weightKg,
      unitCost: unitCost,
      salePrice: salePrice,
      lineCostTotal: roundMoney(unitCost * input.orderedQty.clamp(0, double.infinity)),
    );
  }

  Future<OrderWithLines> createOrder(AppSettings settings, OrderInput input) async {
    if (input.lines.isEmpty) throw Exception("Добавьте хотя бы одну позицию в заказ");
    final now = todayIso();
    final orderId = newId();

    return _db.transaction((tx) async {
      final number = await _allocateNumber(tx, "nextOrderNumber", "ЗК");
      final lines = input.lines.map((line) => buildOrderLine(settings, orderId, line)).toList();
      return _orders.create(
        tx,
        Order(
          id: orderId,
          number: number,
          supplier: input.supplier.trim(),
          status: OrderStatus.draft,
          note: input.note.trim(),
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
        lines,
      );
    });
  }

  Future<OrderWithLines> updateDraftOrder(
    AppSettings settings,
    String orderId,
    OrderInput input,
  ) async {
    final existing = await _orders.byId(_db, orderId);
    if (existing == null) throw Exception("Заказ не найден");
    if (existing.order.status != OrderStatus.draft) {
      throw Exception("Редактировать можно только черновик заказа");
    }
    if (input.lines.isEmpty) throw Exception("В заказе должна быть хотя бы одна позиция");

    final lines = input.lines.map((line) {
      final previous = line.productId != null
          ? existing.lines.where((item) => item.productId == line.productId).firstOrNull
          : existing.lines.where((item) => item.productName == line.productName.trim()).firstOrNull;
      final built = buildOrderLine(settings, orderId, line);
      return OrderLine(
        id: previous?.id ?? built.id,
        orderId: built.orderId,
        productId: built.productId,
        productName: built.productName,
        category: built.category,
        barcode: built.barcode,
        sku: built.sku,
        orderedQty: built.orderedQty,
        receivedQty: built.receivedQty,
        sourcePrice: built.sourcePrice,
        weightKg: built.weightKg,
        unitCost: built.unitCost,
        salePrice: built.salePrice,
        lineCostTotal: built.lineCostTotal,
      );
    }).toList();

    await _db.transaction((tx) async {
      await tx.run(
        "UPDATE orders SET supplier = ?, note = ?, fx_rate_to_uzs = ?, logistics_rate_per_kg = ?, "
        "markup_multiplier = ?, round_step_uzs = ?, updated_at = ? WHERE id = ?",
        [
          input.supplier.trim(),
          input.note.trim(),
          settings.fxRateToUzs,
          settings.logisticsRatePerKg,
          settings.markupMultiplier,
          settings.roundStepUzs,
          todayIso(),
          orderId,
        ],
      );
      for (final line in existing.lines) {
        await _orders.deleteLine(tx, line.id);
      }
      for (final line in lines) {
        await _orders.insertLine(tx, line);
      }
      await _orders.recalcTotals(tx, orderId);
    });

    final saved = await _orders.byId(_db, orderId);
    if (saved == null) throw Exception("Заказ не найден");
    return saved;
  }

  Future<void> changeOrderStatus(String orderId, OrderStatus status) =>
      _orders.setStatus(_db, orderId, status);

  /* ------------------------------ Приход ------------------------------ */

  /// Подтверждённый заказ → Приход. Если приход уже создан — возвращает его.
  Future<OperationWithLines> createReceiptFromOrder(String orderId) async {
    final order = await _orders.byId(_db, orderId);
    if (order == null) throw Exception("Заказ не найден");
    if (order.order.status == OrderStatus.draft || order.order.status == OrderStatus.sent) {
      throw Exception("Сначала подтвердите заказ поставщиком");
    }

    final existing = await _db.query(
      "SELECT id FROM operations WHERE order_id = ? AND kind = 'receipt' "
      "AND status IN ('draft','in_progress') ORDER BY created_at DESC LIMIT 1",
      [orderId],
    );
    if (existing.isNotEmpty) {
      final operation = await _operations.byId(_db, existing.first["id"].toString());
      if (operation != null) return operation;
    }

    final pending = order.lines.where((line) => line.pendingQty > 0).toList();
    if (pending.isEmpty) throw Exception("Все позиции заказа уже приняты на склад");

    return _db.transaction((tx) async {
      final number = await _allocateNumber(tx, "nextOperationNumber", "ПРХ");
      final operationId = newId();
      final now = todayIso();
      final lines = <OperationLine>[];
      for (final line in pending) {
        final productId = await _ensureProductForOrderLine(tx, line);
        lines.add(
          OperationLine(
            id: newId(),
            operationId: operationId,
            productId: productId,
            productName: line.productName,
            barcode: line.barcode,
            qty: line.pendingQty,
            pickedQty: 0,
            unitCost: line.unitCost,
            salePrice: line.salePrice,
            lineTotal: roundMoney(line.unitCost * line.pendingQty),
          ),
        );
      }
      return _operations.create(
        tx,
        Operation(
          id: operationId,
          number: number,
          kind: OperationKind.receipt,
          status: OperationStatus.draft,
          orderId: orderId,
          parentId: null,
          partner: order.order.supplier,
          note: "Приход по заказу ${order.order.number}",
          totalQty: 0,
          totalAmount: 0,
          createdAt: now,
          updatedAt: now,
          completedAt: null,
        ),
        lines,
      );
    });
  }

  Future<OperationWithLines> createReceiptDraft({String partner = "Прямой приход"}) async {
    return _db.transaction((tx) async {
      final number = await _allocateNumber(tx, "nextOperationNumber", "ПРХ");
      final now = todayIso();
      return _operations.create(
        tx,
        Operation(
          id: newId(),
          number: number,
          kind: OperationKind.receipt,
          status: OperationStatus.draft,
          orderId: null,
          parentId: null,
          partner: partner,
          note: "Приемка без заказа",
          totalQty: 0,
          totalAmount: 0,
          createdAt: now,
          updatedAt: now,
          completedAt: null,
        ),
        const [],
      );
    });
  }

  /// Сканирование/добавление товара в документ прихода.
  Future<OperationWithLines> addProductToReceipt(String operationId, String productId, {double qty = 1}) async {
    final operation = await _operations.byId(_db, operationId);
    if (operation == null) throw Exception("Приход не найден");
    if (operation.operation.kind != OperationKind.receipt) throw Exception("Операция не является приходом");
    if (operation.operation.status == OperationStatus.done) throw Exception("Приход уже проведён");

    final product = await _products.byId(_db, productId);
    if (product == null) throw Exception("Товар не найден");

    final existing = operation.lines.where((line) => line.productId == productId).firstOrNull;
    if (existing != null) {
      final nextQty = existing.qty + qty;
      await _operations.updateLine(
        _db,
        existing.copyWith(qty: nextQty, lineTotal: roundMoney(existing.unitCost * nextQty)),
      );
    } else {
      await _operations.insertLine(
        _db,
        OperationLine(
          id: newId(),
          operationId: operationId,
          productId: productId,
          productName: product.name,
          barcode: product.barcode,
          qty: qty,
          pickedQty: 0,
          unitCost: product.unitCost,
          salePrice: product.salePrice,
          lineTotal: roundMoney(product.unitCost * qty),
        ),
      );
      await _operations.recalcTotals(_db, operationId);
    }

    final saved = await _operations.byId(_db, operationId);
    if (saved == null) throw Exception("Приход не найден");
    return saved;
  }

  Future<OperationWithLines> setReceiptLineQty(String operationId, String lineId, double qty) async {
    final operation = await _operations.byId(_db, operationId);
    if (operation == null) throw Exception("Приход не найден");
    if (operation.operation.status == OperationStatus.done) throw Exception("Приход уже проведён");
    final line = operation.lines.where((item) => item.id == lineId).firstOrNull;
    if (line == null) throw Exception("Позиция не найдена");

    if (qty <= 0) {
      await _operations.deleteLine(_db, lineId);
    } else {
      await _operations.updateLine(_db, line.copyWith(qty: qty, lineTotal: roundMoney(line.unitCost * qty)));
    }

    final saved = await _operations.byId(_db, operationId);
    if (saved == null) throw Exception("Приход не найден");
    return saved;
  }

  /// Проведение прихода: средневзвешенная себестоимость, обновление salePrice,
  /// увеличение остатка, прогресс по заказу — одной транзакцией.
  Future<void> postReceipt(String operationId, AppSettings settings) async {
    final operation = await _operations.byId(_db, operationId);
    if (operation == null) throw Exception("Приход не найден");
    if (operation.operation.status == OperationStatus.done) throw Exception("Приход уже проведён");
    if (operation.lines.isEmpty) throw Exception("Добавьте хотя бы один товар");

    await _db.transaction((tx) async {
      final now = todayIso();
      for (final line in operation.lines) {
        final product = await _products.byId(tx, line.productId);
        if (product == null) throw Exception("Товар «${line.productName}» не найден");

        final currentQty = product.stockQty;
        final currentCost = product.unitCost;
        final incomingCost = line.unitCost;
        final newQty = currentQty + line.qty;
        final newAvg = currentQty + line.qty <= 0
            ? 0.0
            : roundMoney((currentQty * currentCost + line.qty * incomingCost) / newQty);
        final newSalePrice = calcSalePrice(
          unitCost: newAvg,
          markupMultiplier: product.markupMultiplier > 0 ? product.markupMultiplier : settings.markupMultiplier,
          roundStepUzs: settings.roundStepUzs,
        );

        await tx.run(
          "UPDATE products SET stock_qty = stock_qty + ?, unit_cost = ?, sale_price = ?, updated_at = ? "
          "WHERE id = ?",
          [line.qty, newAvg, newSalePrice, now, product.id],
        );
        await tx.run(
          "UPDATE operation_lines SET unit_cost = ?, sale_price = ?, line_total = ? WHERE id = ?",
          [incomingCost, newSalePrice, roundMoney(incomingCost * line.qty), line.id],
        );

        if (operation.operation.orderId != null) {
          await tx.run(
            "UPDATE order_lines SET received_qty = MIN(ordered_qty, received_qty + ?) "
            "WHERE order_id = ? AND product_id = ?",
            [line.qty, operation.operation.orderId, product.id],
          );
        }
      }

      await _operations.recalcTotals(tx, operationId);
      await _operations.setStatus(tx, operationId, OperationStatus.done, completedAt: now);

      final orderId = operation.operation.orderId;
      if (orderId != null) {
        final remaining = await tx.query(
          "SELECT COUNT(*) AS c FROM order_lines WHERE order_id = ? AND received_qty < ordered_qty",
          [orderId],
        );
        if (toNumber(remaining.first["c"]).round() == 0) {
          await _orders.setStatus(tx, orderId, OrderStatus.received);
        }
      }
    });
  }

  /* ------------------- Продажа → Сборка → Отгрузка ------------------- */

  Future<OperationWithLines> createSale({
    required String customer,
    String note = "",
    required List<SaleLineInput> lines,
  }) async {
    if (lines.isEmpty) throw Exception("Добавьте товары в продажу");

    return _db.transaction((tx) async {
      final prepared = <({Product product, double qty})>[];
      for (final line in lines) {
        final product = await _products.byId(tx, line.productId);
        if (product == null) throw Exception("Товар не найден");
        final free = availableQty(product.stockQty, product.reservedQty);
        if (line.qty <= 0) throw Exception("Количество должно быть больше нуля");
        if (free < line.qty) {
          throw Exception("«${product.name}»: доступно ${formatQty(free)} шт., запрошено ${formatQty(line.qty)}");
        }
        prepared.add((product: product, qty: line.qty));
      }

      final number = await _allocateNumber(tx, "nextOperationNumber", "ПРД");
      final pickNumber = await _allocateNumber(tx, "nextOperationNumber", "СБР");
      final now = todayIso();
      final saleId = newId();
      final buyer = customer.trim().isEmpty ? "Розничный покупатель" : customer.trim();

      final saleLines = prepared.map((item) {
        return OperationLine(
          id: newId(),
          operationId: saleId,
          productId: item.product.id,
          productName: item.product.name,
          barcode: item.product.barcode,
          qty: item.qty,
          pickedQty: 0,
          unitCost: item.product.unitCost,
          salePrice: item.product.salePrice,
          lineTotal: roundMoney(item.product.salePrice * item.qty),
        );
      }).toList();

      final sale = await _operations.create(
        tx,
        Operation(
          id: saleId,
          number: number,
          kind: OperationKind.sale,
          status: OperationStatus.inProgress,
          orderId: null,
          parentId: null,
          partner: buyer,
          note: note.trim(),
          totalQty: 0,
          totalAmount: 0,
          createdAt: now,
          updatedAt: now,
          completedAt: null,
        ),
        saleLines,
      );

      for (final item in prepared) {
        await _products.reserve(tx, item.product.id, item.qty);
      }

      final pickId = newId();
      await _operations.create(
        tx,
        Operation(
          id: pickId,
          number: pickNumber,
          kind: OperationKind.pick,
          status: OperationStatus.inProgress,
          orderId: null,
          parentId: saleId,
          partner: buyer,
          note: "Сборка по продаже $number",
          totalQty: 0,
          totalAmount: 0,
          createdAt: now,
          updatedAt: now,
          completedAt: null,
        ),
        saleLines
            .map(
              (line) => OperationLine(
                id: newId(),
                operationId: pickId,
                productId: line.productId,
                productName: line.productName,
                barcode: line.barcode,
                qty: line.qty,
                pickedQty: 0,
                unitCost: line.unitCost,
                salePrice: line.salePrice,
                lineTotal: line.lineTotal,
              ),
            )
            .toList(),
      );

      return sale;
    });
  }

  /// Сборка: отмечаем собранные единицы. Когда собрано всё — продажа готова к отгрузке.
  Future<void> updatePickProgress(String pickId, String lineId, double delta) async {
    final operation = await _operations.byId(_db, pickId);
    if (operation == null) throw Exception("Операция сборки не найдена");
    if (operation.operation.status == OperationStatus.done) throw Exception("Сборка уже завершена");
    final line = operation.lines.where((item) => item.id == lineId).firstOrNull;
    if (line == null) throw Exception("Позиция не найдена");

    final nextPicked = (line.pickedQty + delta).clamp(0, line.qty).toDouble();
    await _db.transaction((tx) async {
      await tx.run("UPDATE operation_lines SET picked_qty = ? WHERE id = ?", [nextPicked, lineId]);
      await _operations.recalcTotals(tx, pickId);

      final rows = await tx.query(
        "SELECT COALESCE(SUM(picked_qty), 0) AS picked, COALESCE(SUM(qty), 0) AS total "
        "FROM operation_lines WHERE operation_id = ?",
        [pickId],
      );
      final picked = toNumber(rows.first["picked"]);
      final total = toNumber(rows.first["total"]);
      final ready = total > 0 && picked >= total;

      await _operations.setStatus(
        tx,
        pickId,
        ready ? OperationStatus.ready : OperationStatus.inProgress,
      );
      final parentId = operation.operation.parentId;
      if (parentId != null) {
        await _operations.setStatus(
          tx,
          parentId,
          ready ? OperationStatus.ready : OperationStatus.inProgress,
        );
      }
    });
  }

  Future<void> completePick(String pickId) async {
    final operation = await _operations.byId(_db, pickId);
    if (operation == null) throw Exception("Сборка не найдена");
    final notPicked = operation.lines.any((line) => line.pickedQty < line.qty);
    if (notPicked) throw Exception("Не все позиции собраны");

    await _db.transaction((tx) async {
      await _operations.setStatus(tx, pickId, OperationStatus.ready);
      final parentId = operation.operation.parentId;
      if (parentId != null) await _operations.setStatus(tx, parentId, OperationStatus.ready);
    });
  }

  Future<OperationWithLines> createShipmentFromSale(String saleId) async {
    final sale = await _operations.byId(_db, saleId);
    if (sale == null) throw Exception("Продажа не найдена");
    if (sale.operation.kind != OperationKind.sale) throw Exception("Операция не является продажей");
    if (sale.operation.status == OperationStatus.done) throw Exception("Продажа уже отгружена");
    if (sale.operation.status != OperationStatus.ready) {
      throw Exception("Сначала завершите сборку по продаже");
    }

    final existing = await _db.query(
      "SELECT id FROM operations WHERE kind = 'shipment' AND parent_id = ? "
      "AND status IN ('draft','in_progress') LIMIT 1",
      [saleId],
    );
    if (existing.isNotEmpty) {
      final operation = await _operations.byId(_db, existing.first["id"].toString());
      if (operation != null) return operation;
    }

    return _db.transaction((tx) async {
      final number = await _allocateNumber(tx, "nextOperationNumber", "ОТГ");
      final shipmentId = newId();
      final now = todayIso();
      return _operations.create(
        tx,
        Operation(
          id: shipmentId,
          number: number,
          kind: OperationKind.shipment,
          status: OperationStatus.inProgress,
          orderId: null,
          parentId: saleId,
          partner: sale.operation.partner,
          note: "Отгрузка по продаже ${sale.operation.number}",
          totalQty: 0,
          totalAmount: 0,
          createdAt: now,
          updatedAt: now,
          completedAt: null,
        ),
        sale.lines
            .map(
              (line) => OperationLine(
                id: newId(),
                operationId: shipmentId,
                productId: line.productId,
                productName: line.productName,
                barcode: line.barcode,
                qty: line.qty,
                pickedQty: 0,
                unitCost: line.unitCost,
                salePrice: line.salePrice,
                lineTotal: line.lineTotal,
              ),
            )
            .toList(),
      );
    });
  }

  /// Проверка отгрузки сканером: +1 к проверенному количеству позиции.
  Future<({OperationLine line, bool completed})> verifyShipmentScan(
    String shipmentId,
    String code,
  ) async {
    final shipment = await _operations.byId(_db, shipmentId);
    if (shipment == null) throw Exception("Отгрузка не найдена");
    if (shipment.operation.status == OperationStatus.done) throw Exception("Отгрузка уже проведена");

    final normalized = barcodeCandidates(code);
    OperationLine? line;
    for (final item in shipment.lines) {
      if (normalized.contains(normalizeBarcode(item.barcode))) {
        line = item;
        break;
      }
    }
    line ??= shipment.lines
        .where((item) => item.productName.toLowerCase() == code.trim().toLowerCase())
        .firstOrNull;
    if (line == null) throw Exception("В отгрузке нет товара со штрихкодом ${code.trim()}");
    if (line.pickedQty >= line.qty) throw Exception("«${line.productName}» уже проверен полностью");

    await _db.run("UPDATE operation_lines SET picked_qty = picked_qty + 1 WHERE id = ?", [line.id]);
    final refreshed = await _operations.lines(_db, shipmentId);
    return (
      line: refreshed.where((item) => item.id == line!.id).firstOrNull ?? line,
      completed: false,
    );
  }

  /// Ручная отметка позиции отгрузки (кнопка «Проверить всё» и степпер).
  Future<void> setShipmentLinePicked(String shipmentId, String lineId, double pickedQty) async {
    final shipment = await _operations.byId(_db, shipmentId);
    if (shipment == null) throw Exception("Отгрузка не найдена");
    if (shipment.operation.status == OperationStatus.done) throw Exception("Отгрузка уже проведена");
    final line = shipment.lines.where((item) => item.id == lineId).firstOrNull;
    if (line == null) throw Exception("Позиция не найдена");
    final value = pickedQty.clamp(0, line.qty).toDouble();
    await _db.run("UPDATE operation_lines SET picked_qty = ? WHERE id = ?", [value, lineId]);
    await _operations.recalcTotals(_db, shipmentId);
  }

  /// Отгрузка: проверка собранных позиций, списание остатка и снятие резерва.
  Future<void> postShipment(String shipmentId) async {
    final shipment = await _operations.byId(_db, shipmentId);
    if (shipment == null) throw Exception("Отгрузка не найдена");
    if (shipment.operation.status == OperationStatus.done) throw Exception("Отгрузка уже проведена");
    if (shipment.lines.isEmpty) throw Exception("В отгрузке нет позиций");

    final notReady = shipment.lines.where((line) => line.pickedQty < line.qty).toList();
    if (notReady.isNotEmpty) {
      throw Exception("Не подтверждены позиции: ${notReady.map((line) => line.productName).join(", ")}");
    }

    await _db.transaction((tx) async {
      final now = todayIso();
      for (final line in shipment.lines) {
        final product = await _products.byId(tx, line.productId);
        if (product == null) throw Exception("Товар «${line.productName}» не найден");
        if (product.stockQty < line.qty) {
          throw Exception("Недостаточно остатка по «${product.name}»");
        }
        await _products.ship(tx, line.productId, line.qty);
      }
      await _operations.setStatus(tx, shipmentId, OperationStatus.done, completedAt: now);
      final parentId = shipment.operation.parentId;
      if (parentId != null) {
        await _operations.setStatus(tx, parentId, OperationStatus.done, completedAt: now);
      }
    });
  }

  Future<void> cancelSale(String saleId) async {
    final sale = await _operations.byId(_db, saleId);
    if (sale == null) throw Exception("Продажа не найдена");
    if (sale.operation.status == OperationStatus.done) {
      throw Exception("Проведённую продажу нельзя отменить");
    }

    await _db.transaction((tx) async {
      for (final line in sale.lines) {
        await tx.run(
          "UPDATE products SET reserved_qty = MAX(0, reserved_qty - ?), updated_at = ? WHERE id = ?",
          [line.qty, todayIso(), line.productId],
        );
      }
      await _operations.setStatus(tx, saleId, OperationStatus.cancelled);
      final children = await tx.query(
        "SELECT id FROM operations WHERE parent_id = ? AND status <> 'done'",
        [saleId],
      );
      for (final child in children) {
        await _operations.setStatus(tx, child["id"].toString(), OperationStatus.cancelled);
      }
    });
  }

  Future<Product?> findProductForScan(String code) => _products.byCode(_db, code);

  Future<List<OrderLine>> orderLines(String orderId) => _orders.lines(_db, orderId);

  /* ----------------------------- helpers ----------------------------- */

  /// Товар для позиции заказа, у которой ещё нет карточки на складе.
  Future<String> _ensureProductForOrderLine(SqlExecutor db, OrderLine line) async {
    if (line.productId != null) return line.productId!;

    if (line.barcode.isNotEmpty) {
      final byBarcode = await _products.byBarcode(db, line.barcode);
      if (byBarcode != null) {
        await db.run("UPDATE order_lines SET product_id = ? WHERE id = ?", [byBarcode.id, line.id]);
        return byBarcode.id;
      }
    }

    final now = todayIso();
    final product = Product(
      id: newId(),
      name: line.productName,
      category: line.category,
      sku: await _uniqueSku(db, line.sku, line.category),
      barcode: normalizeBarcode(line.barcode),
      description: "",
      sourcePrice: line.sourcePrice,
      fxRateToUzs: 0,
      weightKg: line.weightKg,
      logisticsRatePerKg: 0,
      markupMultiplier: 3,
      extraCostPerUnit: 0,
      unitCost: line.unitCost,
      salePrice: line.salePrice,
      stockQty: 0,
      reservedQty: 0,
      createdAt: now,
      updatedAt: now,
    );
    await _products.insert(db, product);
    await db.run("UPDATE order_lines SET product_id = ? WHERE id = ?", [product.id, line.id]);
    return product.id;
  }

  Future<String> _allocateNumber(SqlExecutor tx, String key, String prefix) async {
    final rows = await tx.query("SELECT value FROM settings WHERE key = ?", [key]);
    var current = 1001;
    if (rows.isNotEmpty) {
      final raw = rows.first["value"].toString();
      try {
        final parsed = toNumber(jsonDecode(raw)).round();
        if (parsed > 0) current = parsed;
      } catch (_) {
        final parsed = toNumber(raw).round();
        if (parsed > 0) current = parsed;
      }
    }
    await tx.run(
      "INSERT INTO settings (key, value) VALUES (?, ?) "
      "ON CONFLICT (key) DO UPDATE SET value = excluded.value",
      [key, jsonEncode(current + 1)],
    );
    return "$prefix-$current";
  }

  Future<String> _uniqueSku(SqlExecutor db, String desired, Category category) async {
    final base = desired.trim().isEmpty
        ? "VS-${category.name.substring(0, 3).toUpperCase()}-${DateTime.now().millisecondsSinceEpoch % 100000}"
        : desired.trim();
    var candidate = base;
    var attempt = 1;
    while (await _products.bySku(db, candidate) != null) {
      attempt += 1;
      candidate = "$base-$attempt";
    }
    return candidate;
  }

  Future<void> _assertBarcodeFree(SqlExecutor db, String barcode, {String? exceptProductId}) async {
    if (barcode.trim().isEmpty) return;
    final existing = await _products.byBarcode(db, barcode);
    if (existing != null && existing.id != exceptProductId) {
      throw Exception("Штрихкод $barcode уже привязан к «${existing.name}»");
    }
  }
}
