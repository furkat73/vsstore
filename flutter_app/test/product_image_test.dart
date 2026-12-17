import "dart:io";
import "dart:typed_data";

import "package:flutter_test/flutter_test.dart";
import "package:sqflite_common_ffi/sqflite_ffi.dart";
import "package:victoria_inventory/data/app_database.dart";
import "package:victoria_inventory/data/products_repository.dart";
import "package:victoria_inventory/domain/models.dart";
import "package:victoria_inventory/services/product_image_service.dart";

final Uint8List pngBytes = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // сигнатура PNG
  0x01, 0x02, 0x03, 0x04,
]);

final Uint8List jpgBytes = Uint8List.fromList([
  0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, // сигнатура JPEG
  0x4A, 0x46, 0x49, 0x46,
]);

void main() {
  group("Определение формата изображения", () {
    test("распознаёт JPG, PNG, GIF, WebP и BMP по сигнатуре", () {
      expect(sniffImageExtension(jpgBytes), "jpg");
      expect(sniffImageExtension(pngBytes), "png");
      expect(sniffImageExtension([0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x00]), "gif");
      expect(
        sniffImageExtension([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50, 0]),
        "webp",
      );
      expect(sniffImageExtension([0x42, 0x4D, 0x00, 0x00]), "bmp");
    });

    test("текст и пустые байты не считаются картинкой", () {
      expect(sniffImageExtension([]), isNull);
      expect(sniffImageExtension("<html>not an image</html>".codeUnits), isNull);
      expect(sniffImageExtension(Uint8List.fromList([0xFF, 0xD8])), isNull);
    });
  });

  group("Ссылка на фото", () {
    test("подставляет https://, если схема не указана", () {
      expect(normalizeImageUrl("www.victoriassecret.com/p/123")?.toString(), "https://www.victoriassecret.com/p/123");
      expect(normalizeImageUrl("//cdn.example.com/a.jpg")?.toString(), "https://cdn.example.com/a.jpg");
      expect(normalizeImageUrl("http://example.com/a.png")?.scheme, "http");
      expect(normalizeImageUrl("https://example.com/a.png")?.scheme, "https");
    });

    test("отклоняет пустые и небезопасные ссылки", () {
      expect(normalizeImageUrl(""), isNull);
      expect(normalizeImageUrl("   "), isNull);
      expect(normalizeImageUrl("javascript:alert(1)"), isNull);
      expect(normalizeImageUrl("ftp://example.com/a.jpg"), isNull);
      expect(normalizeImageUrl("https://"), isNull);
    });
  });

  group("Поиск картинки в HTML-странице товара", () {
    final base = Uri.parse("https://www.victoriassecret.com/us/p/123");

    test("берёт og:image и раскрывает относительную ссылку и HTML-сущности", () {
      const html = '''
        <html><head>
          <meta content="https://cdn.example.com/cover.jpg" property="og:image">
          <meta property="og:image" content="/images/other.jpg?a=1&amp;b=2">
        </head><body></body></html>
      ''';
      expect(extractImageUrlFromHtml(html, base).toString(), "https://cdn.example.com/cover.jpg");

      const relative = '<meta property="og:image" content="/images/other.jpg?a=1&amp;b=2">';
      expect(
        extractImageUrlFromHtml(relative, base).toString(),
        "https://www.victoriassecret.com/images/other.jpg?a=1&b=2",
      );
    });

    test("использует twitter:image, link[image_src] или первую картинку", () {
      const twitter = '<meta name="twitter:image" content="//cdn.example.com/tw.jpg">';
      expect(extractImageUrlFromHtml(twitter, base).toString(), "https://cdn.example.com/tw.jpg");

      const link = '<link rel="image_src" href="img/main.png">';
      expect(extractImageUrlFromHtml(link, base).toString(), "https://www.victoriassecret.com/us/p/img/main.png");

      const img = '<img src="data:image/png;base64,AAAA"><img src=\'/media/product.jpg\' alt="x">';
      expect(extractImageUrlFromHtml(img, base).toString(), "https://www.victoriassecret.com/media/product.jpg");
    });

    test("возвращает null, если картинки нет", () {
      expect(extractImageUrlFromHtml("<html><body><p>Нет фото</p></body></html>", base), isNull);
    });
  });

  group("Хранение и загрузка фото", () {
    late Directory tempDir;
    late ProductImageService service;

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp("vs_product_image_test_");
      service = ProductImageService(() async => tempDir.path);
    });

    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test("saveBytes сохраняет файл с правильным расширением и отклоняет мусор", () async {
      final path = await service.saveBytes(pngBytes);
      expect(path, endsWith(".png"));
      expect(await File(path).readAsBytes(), pngBytes);
      expect(File(path).parent.path, endsWith(ProductImageService.folderName));

      await expectLater(service.saveBytes(Uint8List(0)), throwsA(isA<Exception>()));
      await expectLater(
        service.saveBytes(Uint8List.fromList("просто текст".codeUnits)),
        throwsA(isA<Exception>()),
      );
      await expectLater(
        service.saveBytes(Uint8List(ProductImageService.maxImageBytes + 1)),
        throwsA(isA<Exception>()),
      );
    });

    test("deleteManaged удаляет только свои файлы", () async {
      final path = await service.saveBytes(jpgBytes);
      final outside = File("${tempDir.path}${Platform.pathSeparator}other.jpg");
      await outside.writeAsBytes(jpgBytes);

      await service.deleteManaged(path);
      expect(await File(path).exists(), isFalse);

      await service.deleteManaged(outside.path);
      expect(await outside.exists(), isTrue);
      await service.deleteManaged(null);
      await service.deleteManaged("");
    });

    test("скачивает фото по ссылке на страницу товара и по прямой ссылке", () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      server.listen((request) async {
        final response = request.response;
        switch (request.uri.path) {
          case "/page":
            response.headers.contentType = ContentType.html;
            response.write(
              '<!doctype html><html><head><meta property="og:image" content="/img/photo.png?w=600&amp;h=600"></head></html>',
            );
          case "/img/photo.png":
            response.headers.contentType = ContentType("image", "png");
            response.add(pngBytes);
          case "/direct.jpg":
            response.headers.contentType = ContentType("image", "jpeg");
            response.add(jpgBytes);
          case "/no-image":
            response.headers.contentType = ContentType.html;
            response.write("<html><body>Нет картинки</body></html>");
          default:
            response.statusCode = 404;
        }
        await response.close();
      });
      addTearDown(() => server.close(force: true));
      final origin = "http://${server.address.address}:${server.port}";

      final fromPage = await service.downloadFromUrl("$origin/page");
      expect(fromPage, endsWith(".png"));
      expect(await File(fromPage).readAsBytes(), pngBytes);

      final direct = await service.downloadFromUrl("$origin/direct.jpg");
      expect(direct, endsWith(".jpg"));
      expect(await File(direct).readAsBytes(), jpgBytes);

      await expectLater(service.downloadFromUrl("$origin/no-image"), throwsA(isA<Exception>()));
      await expectLater(service.downloadFromUrl("$origin/error"), throwsA(isA<Exception>()));
      await expectLater(service.downloadFromUrl("ftp://example.com/a.jpg"), throwsA(isA<Exception>()));
    });
  });

  group("Миграция схемы базы и фото товара", () {
    setUpAll(sqfliteFfiInit);

    test("обновляет базу v1 до v2 и сохраняет фото через репозиторий", () async {
      final tempDir = await Directory.systemTemp.createTemp("vs_migration_test_");
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final dbPath = "${tempDir.path}${Platform.pathSeparator}legacy.db";

      final legacy = await databaseFactoryFfi.openDatabase(
        dbPath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute("""
              CREATE TABLE products (
                id TEXT PRIMARY KEY,
                name TEXT NOT NULL,
                category TEXT NOT NULL CHECK (category IN ('skincare','perfume','pajamas')),
                sku TEXT NOT NULL UNIQUE,
                barcode TEXT NOT NULL DEFAULT '',
                description TEXT NOT NULL DEFAULT '',
                source_price REAL NOT NULL DEFAULT 0,
                fx_rate_to_uzs REAL NOT NULL DEFAULT 0,
                weight_kg REAL NOT NULL DEFAULT 0,
                logistics_rate_per_kg REAL NOT NULL DEFAULT 0,
                markup_multiplier REAL NOT NULL DEFAULT 3,
                extra_cost_per_unit REAL NOT NULL DEFAULT 0,
                unit_cost REAL NOT NULL DEFAULT 0,
                sale_price REAL NOT NULL DEFAULT 0,
                stock_qty REAL NOT NULL DEFAULT 0,
                reserved_qty REAL NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
              )
            """);
            await db.execute("""
              CREATE TABLE schema_migrations (
                version INTEGER PRIMARY KEY,
                name TEXT NOT NULL,
                applied_at TEXT NOT NULL
              )
            """);
            await db.insert("schema_migrations", {
              "version": 1,
              "name": "initial_schema",
              "applied_at": "2026-01-01T00:00:00.000Z",
            });
            await db.insert("products", {
              "id": "p_old",
              "name": "Bare Vanilla",
              "category": "perfume",
              "sku": "VS-PRF-001",
              "barcode": "6675581000017",
              "description": "Спрей",
              "source_price": 24,
              "fx_rate_to_uzs": 12750,
              "weight_kg": 0.45,
              "logistics_rate_per_kg": 12100,
              "markup_multiplier": 3,
              "extra_cost_per_unit": 0,
              "unit_cost": 311445,
              "sale_price": 935000,
              "stock_qty": 5,
              "reserved_qty": 0,
              "created_at": "2026-01-01",
              "updated_at": "2026-01-01",
            });
          },
        ),
      );
      await legacy.close();

      final database = AppDatabase(factory: databaseFactoryFfi, path: dbPath);
      await database.open();
      addTearDown(database.close);

      final columns = await database.query("PRAGMA table_info(products)");
      expect(columns.map((row) => row["name"]), contains("image_path"));
      final migrations = await database.query("SELECT version, name FROM schema_migrations ORDER BY version");
      expect(migrations.map((row) => row["version"]), [1, 2]);
      expect(migrations.last["name"], "product_image");

      final repo = const ProductsRepository();
      final old = await repo.byId(database, "p_old");
      expect(old, isNotNull);
      expect(old!.imagePath, "");

      final withImage = old.copyWith(imagePath: "/tmp/product-images/p_old.jpg");
      await repo.update(database, withImage);
      expect((await repo.byId(database, "p_old"))!.imagePath, "/tmp/product-images/p_old.jpg");

      final inserted = Product(
        id: "p_new",
        name: "Bombshell",
        category: Category.perfume,
        sku: "VS-PRF-002",
        barcode: "",
        description: "",
        imagePath: "/tmp/product-images/p_new.png",
        sourcePrice: 58,
        fxRateToUzs: 12750,
        weightKg: 0.35,
        logisticsRatePerKg: 12100,
        markupMultiplier: 3,
        extraCostPerUnit: 0,
        unitCost: 750000,
        salePrice: 2250000,
        stockQty: 1,
        reservedQty: 0,
        createdAt: "2026-01-02",
        updatedAt: "2026-01-02",
      );
      await repo.insert(database, inserted);
      expect((await repo.byId(database, "p_new"))!.imagePath, "/tmp/product-images/p_new.png");

      await repo.updateImage(database, "p_new", "");
      expect((await repo.byId(database, "p_new"))!.imagePath, "");
    });

    test("новая база создаётся сразу со схемой v2", () async {
      final tempDir = await Directory.systemTemp.createTemp("vs_fresh_test_");
      addTearDown(() async {
        if (await tempDir.exists()) await tempDir.delete(recursive: true);
      });
      final database = AppDatabase(
        factory: databaseFactoryFfi,
        path: "${tempDir.path}${Platform.pathSeparator}fresh.db",
      );
      await database.open();
      addTearDown(database.close);

      expect(latestSchemaVersion, 2);
      final columns = await database.query("PRAGMA table_info(products)");
      expect(columns.map((row) => row["name"]), contains("image_path"));
      final migrated = await database.query("SELECT version FROM schema_migrations");
      expect(migrated.single["version"], 2);
    });
  });
}
