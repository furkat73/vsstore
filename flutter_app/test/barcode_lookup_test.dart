import "package:flutter_test/flutter_test.dart";
import "package:victoria_inventory/domain/models.dart";
import "package:victoria_inventory/services/barcode_lookup_service.dart";

void main() {
  group("встроенный каталог", () {
    test("содержит реальные коды с упаковок и корректные категории", () {
      const catalog = BarcodeLookupService.builtInCatalog;
      expect(catalog["0800074212817"]?.category, Category.skincare);
      expect(catalog["0198765372323"]?.category, Category.pajamas);
      expect(catalog["1200198043103"]?.name, "Body Cream");
      expect(catalog["1200198043677"]?.name, "Body Lotion");
      expect(catalog["0667560179432"]?.category, Category.perfume);
      expect(catalog["0197575195795"]?.name, "Eau de Parfum");
    });

    test("распознаёт код в формате UPC-A без ведущего нуля", () async {
      const service = BarcodeLookupService();
      final info = await service.lookup("667560179432");
      expect(info?.name, "Fragrance Mist");
      expect(info?.category, Category.perfume);
      expect(info?.source, "встроенный каталог");
    });

    test("распознаёт EAN-13 с пробелами и переводами строк", () async {
      const service = BarcodeLookupService();
      final info = await service.lookup("0\r\n667 560 179432");
      expect(info?.name, "Fragrance Mist");
      expect(info?.source, "встроенный каталог");
    });

    test("короткий или нечисловой код не ищется", () async {
      const service = BarcodeLookupService();
      expect(await service.lookup("123"), isNull);
      expect(await service.lookup("ABC-123456"), isNull);
    });
  });

  group("разбор Open Facts", () {
    test("берёт название, бренд, объём и категорию", () {
      final info = parseOpenFacts({
        "status": 1,
        "product": {
          "product_name": "BARE VANILLA",
          "brands": "Victoria's Secret",
          "quantity": "250 ml",
          "categories": "Body Care, Fragrance Mists",
          "image_front_url": "https://cdn.example.com/bare-vanilla.png",
        },
      }, source: "Open Beauty Facts");

      expect(info, isNotNull);
      expect(info!.name, "Bare Vanilla");
      expect(
        info.description,
        "Victoria's Secret · 250 ml · Body Care, Fragrance Mists",
      );
      expect(info.imageUrl, "https://cdn.example.com/bare-vanilla.png");
      expect(info.category, Category.perfume);
      expect(info.source, "Open Beauty Facts");
    });

    test("пустой ответ и status=0 дают null", () {
      expect(parseOpenFacts(null), isNull);
      expect(parseOpenFacts({"status": 0}), isNull);
      expect(parseOpenFacts({"status": 1, "product": {}}), isNull);
    });

    test("разбирает первый товар из поискового ответа", () {
      final info = parseOpenFactsSearch({
        "products": [
          {
            "product_name": "Bare Vanilla Body Lotion",
            "brands": "Victoria's Secret",
            "quantity": "236 ml",
            "categories": "Body Lotion",
          },
        ],
      }, source: "Open Beauty Facts");

      expect(info, isNotNull);
      expect(info!.name, "Bare Vanilla Body Lotion");
      expect(info.category, Category.skincare);
      expect(info.source, "Open Beauty Facts");
    });

    test("пустой поисковый ответ дает null", () {
      expect(parseOpenFactsSearch({"products": []}), isNull);
      expect(parseOpenFactsSearch(null), isNull);
    });
  });

  group("разбор UPCitemdb", () {
    test("собирает описание из бренда, описания и категории", () {
      final info = parseUpcItemDb({
        "code": "OK",
        "items": [
          {
            "title": "Victoria's Secret Body Lotion",
            "brand": "Victoria's Secret",
            "description": "Coconut Milk & Rose 236 ml",
            "category": "Health & Beauty",
            "images": ["https://cdn.example.com/body-lotion.jpg"],
          },
        ],
      });

      expect(info, isNotNull);
      expect(info!.name, "Victoria's Secret Body Lotion");
      expect(info.description, "Coconut Milk & Rose 236 ml · Health & Beauty");
      expect(info.imageUrl, "https://cdn.example.com/body-lotion.jpg");
      expect(info.category, Category.skincare);
      expect(info.source, "UPCitemdb");
    });

    test("ошибки и пустой список дают null", () {
      expect(parseUpcItemDb({"code": "TOO_FAST"}), isNull);
      expect(parseUpcItemDb({"code": "OK", "items": []}), isNull);
    });
  });

  group("веб-поиск по штрихкоду", () {
    test("строит URL поиска Victoria's Secret с нормализованным кодом", () {
      final uri = BarcodeLookupService.browserSearchUri("0 197575 053392");
      expect(uri.host, "www.victoriassecret.com");
      expect(uri.path, "/us/search");
      expect(uri.queryParameters["searchTerm"], "0197575053392");
    });

    test("разбирает RSS результаты сайта и извлекает ссылку товара", () {
      final info = parseWebSearchRss("""
        <rss><channel><item>
          <title><![CDATA[Pure Seduction Fragrance Mist | Victoria's Secret]]></title>
          <link>https://www.victoriassecret.com/us/p/pure-seduction</link>
          <description><![CDATA[Fragrance mist 250 ml &amp; more]]></description>
        </item></channel></rss>
        """, code: "0197575053392");

      expect(info, isNotNull);
      expect(info!.name, "Pure Seduction Fragrance Mist");
      expect(info.brand, "Victoria’s Secret");
      expect(info.category, Category.perfume);
      expect(
        info.imageUrl,
        "https://www.victoriassecret.com/us/p/pure-seduction",
      );
      expect(info.source, "сайт Victoria’s Secret");
    });

    test("возвращает несколько различных товаров из RSS", () {
      final results = parseWebSearchRssResults("""
        <rss><channel>
          <item>
            <title><![CDATA[Pure Seduction Fragrance Mist | Victoria's Secret]]></title>
            <link>https://www.victoriassecret.com/us/p/pure-seduction</link>
            <description>Fragrance mist 250 ml</description>
          </item>
          <item>
            <title><![CDATA[Love Spell Body Lotion | Victoria's Secret]]></title>
            <link>https://www.victoriassecret.com/us/p/love-spell</link>
            <description>Body lotion 236 ml</description>
          </item>
          <item>
            <title><![CDATA[Pure Seduction Fragrance Mist | Victoria's Secret]]></title>
            <link>https://www.victoriassecret.com/us/p/pure-seduction</link>
            <description>Fragrance mist 250 ml</description>
          </item>
        </channel></rss>
        """, code: "0197575053392");

      expect(results, hasLength(2));
      expect(results.map((result) => result.name), [
        "Pure Seduction Fragrance Mist",
        "Love Spell Body Lotion",
      ]);
    });

    test("игнорирует пустой RSS и элементы без ссылки", () {
      expect(parseWebSearchRss(null, code: "0197575053392"), isNull);
      expect(
        parseWebSearchRss(
          "<rss><item><title>Product</title></item></rss>",
          code: "0197575053392",
        ),
        isNull,
      );
    });
  });

  group("определение категории", () {
    test("парфюм, уход и пижамы", () {
      expect(guessCategory("Fragrance Mist"), Category.perfume);
      expect(guessCategory("Eau de Parfum"), Category.perfume);
      expect(guessCategory("Body Lotion"), Category.skincare);
      expect(guessCategory("Shower Gel"), Category.skincare);
      expect(guessCategory("Pajama Set"), Category.pajamas);
      expect(guessCategory("Satin robe"), Category.pajamas);
    });
  });
}
