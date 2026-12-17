/// Доменные модели приложения. Значения совпадают с web-версией (React + SQLite),
/// поэтому JSON-бэкапы совместимы между приложениями.
library;

enum Category { skincare, perfume, pajamas }

const Map<Category, ({String label, String short})> categoryMeta = {
  Category.skincare: (label: "Уход за кожей", short: "Уход"),
  Category.perfume: (label: "Парфюмерия", short: "Парфюм"),
  Category.pajamas: (label: "Пижамы", short: "Пижамы"),
};

Category categoryFromString(String value) => Category.values.firstWhere(
  (item) => item.name == value,
  orElse: () => Category.perfume,
);

String categoryLabel(Category category) => categoryMeta[category]!.label;
String categoryShort(Category category) => categoryMeta[category]!.short;

enum OrderStatus { draft, sent, confirmed, received }

const Map<OrderStatus, String> orderStatusLabels = {
  OrderStatus.draft: "Черновик",
  OrderStatus.sent: "Отправлен",
  OrderStatus.confirmed: "Подтверждён",
  OrderStatus.received: "Принят",
};

OrderStatus orderStatusFromString(String value) => OrderStatus.values.firstWhere(
  (item) => item.name == value,
  orElse: () => OrderStatus.draft,
);

enum OperationKind { receipt, sale, pick, shipment }

const Map<OperationKind, ({String label, String prefix})> operationMeta = {
  OperationKind.receipt: (label: "Приход", prefix: "ПРХ"),
  OperationKind.sale: (label: "Продажа", prefix: "ПРД"),
  OperationKind.pick: (label: "Сборка", prefix: "СБР"),
  OperationKind.shipment: (label: "Отгрузка", prefix: "ОТГ"),
};

OperationKind operationKindFromString(String value) => OperationKind.values.firstWhere(
  (item) => item.name == value,
  orElse: () => OperationKind.receipt,
);

String operationLabel(OperationKind kind) => operationMeta[kind]!.label;

enum OperationStatus { draft, inProgress, ready, done, cancelled }

const Map<OperationStatus, String> operationStatusLabels = {
  OperationStatus.draft: "Черновик",
  OperationStatus.inProgress: "В работе",
  OperationStatus.ready: "Готово к отгрузке",
  OperationStatus.done: "Проведено",
  OperationStatus.cancelled: "Отменено",
};

String operationStatusToSql(OperationStatus status) => switch (status) {
  OperationStatus.draft => "draft",
  OperationStatus.inProgress => "in_progress",
  OperationStatus.ready => "ready",
  OperationStatus.done => "done",
  OperationStatus.cancelled => "cancelled",
};

OperationStatus operationStatusFromString(String value) => OperationStatus.values.firstWhere(
  (item) => operationStatusToSql(item) == value,
  orElse: () => OperationStatus.draft,
);

String operationStatusLabel(OperationStatus status) => operationStatusLabels[status]!;

class Product {
  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.sku,
    required this.barcode,
    required this.description,
    this.imagePath = "",
    required this.sourcePrice,
    required this.fxRateToUzs,
    required this.weightKg,
    required this.logisticsRatePerKg,
    required this.markupMultiplier,
    required this.extraCostPerUnit,
    required this.unitCost,
    required this.salePrice,
    required this.stockQty,
    required this.reservedQty,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final Category category;
  final String sku;
  final String barcode;
  final String description;

  /// Путь к локальному файлу фото товара (пустая строка — фото нет).
  final String imagePath;
  final double sourcePrice;
  final double fxRateToUzs;
  final double weightKg;
  final double logisticsRatePerKg;
  final double markupMultiplier;
  final double extraCostPerUnit;
  final double unitCost;
  final double salePrice;
  final double stockQty;
  final double reservedQty;
  final String createdAt;
  final String updatedAt;

  double get availableQty => (stockQty - reservedQty).clamp(0, double.infinity);

  Product copyWith({
    String? name,
    Category? category,
    String? sku,
    String? barcode,
    String? description,
    String? imagePath,
    double? sourcePrice,
    double? fxRateToUzs,
    double? weightKg,
    double? logisticsRatePerKg,
    double? markupMultiplier,
    double? extraCostPerUnit,
    double? unitCost,
    double? salePrice,
    double? stockQty,
    double? reservedQty,
    String? updatedAt,
  }) {
    return Product(
      id: id,
      name: name ?? this.name,
      category: category ?? this.category,
      sku: sku ?? this.sku,
      barcode: barcode ?? this.barcode,
      description: description ?? this.description,
      imagePath: imagePath ?? this.imagePath,
      sourcePrice: sourcePrice ?? this.sourcePrice,
      fxRateToUzs: fxRateToUzs ?? this.fxRateToUzs,
      weightKg: weightKg ?? this.weightKg,
      logisticsRatePerKg: logisticsRatePerKg ?? this.logisticsRatePerKg,
      markupMultiplier: markupMultiplier ?? this.markupMultiplier,
      extraCostPerUnit: extraCostPerUnit ?? this.extraCostPerUnit,
      unitCost: unitCost ?? this.unitCost,
      salePrice: salePrice ?? this.salePrice,
      stockQty: stockQty ?? this.stockQty,
      reservedQty: reservedQty ?? this.reservedQty,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class Order {
  const Order({
    required this.id,
    required this.number,
    required this.supplier,
    required this.status,
    required this.note,
    required this.currency,
    required this.fxRateToUzs,
    required this.logisticsRatePerKg,
    required this.markupMultiplier,
    required this.roundStepUzs,
    required this.totalQty,
    required this.totalCost,
    required this.createdAt,
    required this.updatedAt,
    required this.confirmedAt,
    required this.receivedAt,
  });

  final String id;
  final String number;
  final String supplier;
  final OrderStatus status;
  final String note;
  final String currency;
  final double fxRateToUzs;
  final double logisticsRatePerKg;
  final double markupMultiplier;
  final double roundStepUzs;
  final double totalQty;
  final double totalCost;
  final String createdAt;
  final String updatedAt;
  final String? confirmedAt;
  final String? receivedAt;
}

class OrderLine {
  const OrderLine({
    required this.id,
    required this.orderId,
    required this.productId,
    required this.productName,
    required this.category,
    required this.barcode,
    required this.sku,
    required this.orderedQty,
    required this.receivedQty,
    required this.sourcePrice,
    required this.weightKg,
    required this.unitCost,
    required this.salePrice,
    required this.lineCostTotal,
  });

  final String id;
  final String orderId;
  final String? productId;
  final String productName;
  final Category category;
  final String barcode;
  final String sku;
  final double orderedQty;
  final double receivedQty;
  final double sourcePrice;
  final double weightKg;
  final double unitCost;
  final double salePrice;
  final double lineCostTotal;

  double get pendingQty => (orderedQty - receivedQty).clamp(0, double.infinity);
}

class OrderWithLines {
  const OrderWithLines({required this.order, required this.lines});

  final Order order;
  final List<OrderLine> lines;
}

class Operation {
  const Operation({
    required this.id,
    required this.number,
    required this.kind,
    required this.status,
    required this.orderId,
    required this.parentId,
    required this.partner,
    required this.note,
    required this.totalQty,
    required this.totalAmount,
    required this.createdAt,
    required this.updatedAt,
    required this.completedAt,
  });

  final String id;
  final String number;
  final OperationKind kind;
  final OperationStatus status;
  final String? orderId;
  final String? parentId;
  final String partner;
  final String note;
  final double totalQty;
  final double totalAmount;
  final String createdAt;
  final String updatedAt;
  final String? completedAt;
}

class OperationLine {
  const OperationLine({
    required this.id,
    required this.operationId,
    required this.productId,
    required this.productName,
    required this.barcode,
    required this.qty,
    required this.pickedQty,
    required this.unitCost,
    required this.salePrice,
    required this.lineTotal,
  });

  final String id;
  final String operationId;
  final String productId;
  final String productName;
  final String barcode;
  final double qty;
  final double pickedQty;
  final double unitCost;
  final double salePrice;
  final double lineTotal;

  OperationLine copyWith({double? qty, double? pickedQty, double? unitCost, double? salePrice, double? lineTotal}) {
    return OperationLine(
      id: id,
      operationId: operationId,
      productId: productId,
      productName: productName,
      barcode: barcode,
      qty: qty ?? this.qty,
      pickedQty: pickedQty ?? this.pickedQty,
      unitCost: unitCost ?? this.unitCost,
      salePrice: salePrice ?? this.salePrice,
      lineTotal: lineTotal ?? this.lineTotal,
    );
  }
}

class OperationWithLines {
  const OperationWithLines({required this.operation, required this.lines});

  final Operation operation;
  final List<OperationLine> lines;

  OperationWithLines copyWith({Operation? operation, List<OperationLine>? lines}) =>
      OperationWithLines(operation: operation ?? this.operation, lines: lines ?? this.lines);
}

class AppSettings {
  const AppSettings({
    required this.fxRateToUzs,
    required this.logisticsRatePerKg,
    required this.markupMultiplier,
    required this.extraCostPerUnit,
    required this.roundStepUzs,
    required this.companyName,
    required this.managerName,
    required this.warehouse,
    required this.currency,
    required this.nextOrderNumber,
    required this.nextOperationNumber,
    required this.seededAt,
  });

  final double fxRateToUzs;
  final double logisticsRatePerKg;
  final double markupMultiplier;
  final double extraCostPerUnit;
  final double roundStepUzs;
  final String companyName;
  final String managerName;
  final String warehouse;
  final String currency;
  final int nextOrderNumber;
  final int nextOperationNumber;
  final String? seededAt;

  AppSettings copyWith({
    double? fxRateToUzs,
    double? logisticsRatePerKg,
    double? markupMultiplier,
    double? extraCostPerUnit,
    double? roundStepUzs,
    String? companyName,
    String? managerName,
    String? warehouse,
    String? currency,
    int? nextOrderNumber,
    int? nextOperationNumber,
    String? seededAt,
  }) {
    return AppSettings(
      fxRateToUzs: fxRateToUzs ?? this.fxRateToUzs,
      logisticsRatePerKg: logisticsRatePerKg ?? this.logisticsRatePerKg,
      markupMultiplier: markupMultiplier ?? this.markupMultiplier,
      extraCostPerUnit: extraCostPerUnit ?? this.extraCostPerUnit,
      roundStepUzs: roundStepUzs ?? this.roundStepUzs,
      companyName: companyName ?? this.companyName,
      managerName: managerName ?? this.managerName,
      warehouse: warehouse ?? this.warehouse,
      currency: currency ?? this.currency,
      nextOrderNumber: nextOrderNumber ?? this.nextOrderNumber,
      nextOperationNumber: nextOperationNumber ?? this.nextOperationNumber,
      seededAt: seededAt ?? this.seededAt,
    );
  }
}

class StockSummary {
  const StockSummary({
    required this.productCount,
    required this.stockQty,
    required this.reservedQty,
    required this.stockValue,
    required this.retailValue,
  });

  final int productCount;
  final double stockQty;
  final double reservedQty;
  final double stockValue;
  final double retailValue;
}
