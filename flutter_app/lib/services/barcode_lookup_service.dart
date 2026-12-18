import "dart:async";
import "dart:convert";
import "dart:io";

import "../domain/barcode.dart";
import "../domain/models.dart";

/// Данные товара, найденные по штрихкоду (встроенный каталог или открытые базы).
class OnlineProductInfo {
  const OnlineProductInfo({
    required this.name,
    required this.category,
    this.brand = "",
    this.description = "",
    this.quantity = "",
    this.imageUrl = "",
    this.source = "",
  });

  final String name;
  final String brand;
  final String description;
  final String quantity;
  final String imageUrl;
  final Category category;
  final String source;
}

/// Автозаполнение карточки товара по штрихкоду.
///
/// Порядок поиска:
/// 1. встроенный каталог известных кодов Victoria’s Secret / Bath & Body Works
///    (работает без интернета);
/// 2. открытые базы Open Beauty Facts / Open Food Facts / Open Products Facts;
/// 3. UPCitemdb (бесплатный пробный доступ, без ключа).
class BarcodeLookupService {
  const BarcodeLookupService();

  static const Duration requestTimeout = Duration(seconds: 8);
  static final Map<String, List<OnlineProductInfo>> _cache = {};
  static const int _cacheLimit = 100;

  /// Встроенные коды с упаковок (реальные фото пользователя).
  static const Map<String, OnlineProductInfo> builtInCatalog = {
    "0800074212817": OnlineProductInfo(
      name: "Gift Set",
      category: Category.skincare,
      brand: "Victoria’s Secret",
      description: "Подарочный набор · 5 fl oz",
      quantity: "5 fl oz",
      source: "встроенный каталог",
    ),
    "0198765372323": OnlineProductInfo(
      name: "Pajama Set",
      category: Category.pajamas,
      brand: "Victoria’s Secret",
      description: "Комплект пижамы · 2 предмета",
      quantity: "2 pcs",
      source: "встроенный каталог",
    ),
    "1200198043103": OnlineProductInfo(
      name: "Body Cream",
      category: Category.skincare,
      brand: "Bath & Body Works",
      description: "Крем для тела · \$18.95",
      source: "встроенный каталог",
    ),
    "1200198043677": OnlineProductInfo(
      name: "Body Lotion",
      category: Category.skincare,
      brand: "Bath & Body Works",
      description: "Лосьон для тела · \$15.95",
      source: "встроенный каталог",
    ),
    "0667560179432": OnlineProductInfo(
      name: "Fragrance Mist",
      category: Category.perfume,
      brand: "Bath & Body Works",
      description: "Парфюмированный спрей · \$25.00",
      source: "встроенный каталог",
    ),
    "0197575195795": OnlineProductInfo(
      name: "Eau de Parfum",
      category: Category.perfume,
      brand: "Victoria’s Secret",
      description: "Парфюмерная вода · \$25.00",
      source: "встроенный каталог",
    ),
  };

  Future<OnlineProductInfo?> lookup(String rawCode) async {
    final candidates = await lookupCandidates(rawCode);
    return candidates.firstOrNull;
  }

  Future<List<OnlineProductInfo>> lookupCandidates(String rawCode) async {
    final code = normalizeBarcode(rawCode);
    if (code.length < 6 || !RegExp(r"^\d+$").hasMatch(code)) return [];
    // Код из одних нулей — заведомо мусорный (пустая/битая наклейка).
    if (code.replaceAll("0", "").isEmpty) return [];

    final variants = barcodeCandidates(code)
        .where((value) => RegExp(r"^\d+$").hasMatch(value) && value.length >= 6)
        .toList();
    if (variants.isEmpty) return [];

    for (final variant in variants) {
      final cached = _cache[variant];
      if (cached != null) return cached;
    }

    // 1. Встроенный каталог — мгновенно и без сети.
    for (final variant in variants) {
      final local = builtInCatalog[variant];
      if (local != null) return [local];
    }

    // 2. Открытые базы — сначала прямые записи, затем поисковый fallback.
    final tasks = <Future<OnlineProductInfo?>>[];
    for (final variant in variants) {
      tasks.add(
        _safe(
          _lookupOpenFacts(
            "world.openbeautyfacts.org",
            variant,
            "Open Beauty Facts",
          ),
        ),
      );
      tasks.add(
        _safe(
          _lookupOpenFacts(
            "world.openfoodfacts.org",
            variant,
            "Open Food Facts",
          ),
        ),
      );
      tasks.add(
        _safe(
          _lookupOpenFacts(
            "world.openproductsfacts.org",
            variant,
            "Open Products Facts",
          ),
        ),
      );
    }
    final results = await Future.wait(tasks);
    final directMatches = _uniqueProducts(
      results.whereType<OnlineProductInfo>(),
    );
    if (directMatches.isNotEmpty) {
      _remember(code, variants, directMatches);
      return directMatches;
    }

    final searchTasks = <Future<OnlineProductInfo?>>[];
    for (final variant in variants) {
      searchTasks.add(
        _safe(
          _lookupOpenFactsSearch(
            "world.openbeautyfacts.org",
            variant,
            "Open Beauty Facts",
          ),
        ),
      );
      searchTasks.add(
        _safe(
          _lookupOpenFactsSearch(
            "world.openfoodfacts.org",
            variant,
            "Open Food Facts",
          ),
        ),
      );
      searchTasks.add(
        _safe(
          _lookupOpenFactsSearch(
            "world.openproductsfacts.org",
            variant,
            "Open Products Facts",
          ),
        ),
      );
    }
    final searchResults = await Future.wait(searchTasks);
    final catalogMatches = _uniqueProducts(
      searchResults.whereType<OnlineProductInfo>(),
    );
    if (catalogMatches.isNotEmpty) {
      _remember(code, variants, catalogMatches);
      return catalogMatches;
    }

    // 3. UPCitemdb — общий каталог розничных товаров (без ключа, с лимитом).
    final upcResults = await Future.wait(
      variants.map((variant) => _safe(_lookupUpcItemDb(variant))),
    );
    final retailMatches = _uniqueProducts(
      upcResults.whereType<OnlineProductInfo>(),
    );

    // Веб-поиск дополняет UPCitemdb вариантами страниц магазинов.
    final webTasks = <Future<List<OnlineProductInfo>>>[];
    for (final variant in variants) {
      for (final siteFilter in [
        "site:victoriassecret.com",
        "site:bathandbodyworks.com",
        "",
      ]) {
        webTasks.add(_safeList(_lookupWebSearch(variant, siteFilter)));
      }
    }
    final webResults = await Future.wait(webTasks);
    final matches = _uniqueProducts([
      ...retailMatches,
      ...webResults.expand((results) => results),
    ]);
    if (matches.isNotEmpty) {
      _remember(code, variants, matches);
      return matches;
    }
    return [];
  }

  static Uri browserSearchUri(String rawCode) {
    final code = normalizeBarcode(rawCode);
    return Uri.https("www.victoriassecret.com", "/us/search", {
      "searchTerm": code,
    });
  }

  static void _remember(
    String code,
    List<String> variants,
    List<OnlineProductInfo> infos,
  ) {
    if (_cache.length >= _cacheLimit) _cache.clear();
    _cache[code] = infos;
    for (final variant in variants) {
      _cache[variant] = infos;
    }
  }

  Future<List<OnlineProductInfo>> _safeList(
    Future<List<OnlineProductInfo>> future,
  ) async {
    try {
      return await future;
    } catch (_) {
      return [];
    }
  }

  Future<OnlineProductInfo?> _safe(Future<OnlineProductInfo?> future) async {
    try {
      return await future;
    } catch (_) {
      return null;
    }
  }

  Future<OnlineProductInfo?> _lookupOpenFacts(
    String host,
    String code,
    String source,
  ) async {
    final uri = Uri.https(host, "/api/v2/product/$code.json", {
      "fields":
          "product_name,product_name_ru,product_name_en,generic_name,brands,quantity,categories,image_url,image_front_url,image_small_url,image_front_small_url",
    });
    return parseOpenFacts(await _getJson(uri), source: source);
  }

  Future<OnlineProductInfo?> _lookupOpenFactsSearch(
    String host,
    String code,
    String source,
  ) async {
    final uri = Uri.https(host, "/api/v2/search", {
      "code": code,
      "page_size": "1",
      "fields":
          "product_name,product_name_ru,product_name_en,generic_name,brands,quantity,categories,image_url,image_front_url,image_small_url,image_front_small_url",
    });
    return parseOpenFactsSearch(await _getJson(uri), source: source);
  }

  Future<OnlineProductInfo?> _lookupUpcItemDb(String code) async {
    final uri = Uri.https("api.upcitemdb.com", "/prod/trial/lookup", {
      "upc": code,
    });
    return parseUpcItemDb(await _getJson(uri));
  }

  Future<List<OnlineProductInfo>> _lookupWebSearch(
    String code,
    String siteFilter,
  ) async {
    final query = ['"$code"', if (siteFilter.isNotEmpty) siteFilter].join(" ");
    final uri = Uri.https("www.bing.com", "/search", {
      "format": "rss",
      "q": query,
    });
    final xml = await _getText(
      uri,
      accept: "application/rss+xml,application/xml,text/xml",
    );
    return parseWebSearchRssResults(xml, code: code);
  }

  Future<Map<String, dynamic>?> _getJson(Uri uri) async {
    final body = await _getText(uri, accept: "application/json");
    if (body == null) return null;
    try {
      final decoded = jsonDecode(body);
      return decoded is Map<String, dynamic> ? decoded : null;
    } on FormatException {
      return null;
    }
  }

  Future<String?> _getText(Uri uri, {required String accept}) async {
    final client = HttpClient()..connectionTimeout = requestTimeout;
    try {
      final request = await client.getUrl(uri).timeout(requestTimeout);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        "Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 "
        "(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36",
      );
      request.headers.set(HttpHeaders.acceptHeader, accept);
      final response = await request.close().timeout(requestTimeout);
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(requestTimeout);
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          body.isEmpty) {
        return null;
      }
      return body;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }
}

/// Разбор RSS выдачи веб-поиска по точному штрихкоду.
OnlineProductInfo? parseWebSearchRss(String? xml, {required String code}) {
  final results = parseWebSearchRssResults(xml, code: code);
  return results.isEmpty ? null : results.first;
}

List<OnlineProductInfo> parseWebSearchRssResults(
  String? xml, {
  required String code,
}) {
  if (xml == null || xml.isEmpty) return [];
  final results = <OnlineProductInfo>[];
  final itemPattern = RegExp(
    r"<item\b[^>]*>(.*?)</item>",
    caseSensitive: false,
    dotAll: true,
  );
  for (final match in itemPattern.allMatches(xml)) {
    final item = match.group(1)!;
    final title = _rssValue(item, "title");
    final link = _rssValue(item, "link");
    final description = _rssValue(item, "description");
    final uri = Uri.tryParse(link);
    if (title.isEmpty || uri == null || !uri.hasScheme || uri.host.isEmpty) {
      continue;
    }

    final text = "$title $description".toLowerCase();
    final host = uri.host.toLowerCase();
    final brand =
        host.contains("victoriassecret.com") ||
            text.contains("victoria's secret") ||
            text.contains("victoria’s secret")
        ? "Victoria’s Secret"
        : host.contains("bathandbodyworks.com") ||
              text.contains("bath & body works") ||
              text.contains("bath and body works")
        ? "Bath & Body Works"
        : "";
    final cleanTitle = _smartTitle(
      title.replaceFirst(RegExp(r"\s*[|–-]\s*[^|–-]+$"), "").trim(),
    );
    if (cleanTitle.isEmpty || cleanTitle.toLowerCase() == code) continue;

    results.add(
      OnlineProductInfo(
        name: cleanTitle,
        brand: brand,
        description: _truncate(_cleanText(description), 160),
        imageUrl: uri.toString(),
        category: guessCategory("$cleanTitle $description"),
        source: brand.isEmpty ? "веб-поиск" : "сайт $brand",
      ),
    );
  }
  return _uniqueProducts(results);
}

List<OnlineProductInfo> _uniqueProducts(Iterable<OnlineProductInfo> infos) {
  final unique = <String, OnlineProductInfo>{};
  for (final info in infos) {
    final key = info.imageUrl.isNotEmpty
        ? info.imageUrl
        : "${info.name.toLowerCase()}|${info.brand.toLowerCase()}";
    unique.putIfAbsent(key, () => info);
  }
  return unique.values.take(12).toList();
}

String _rssValue(String xml, String tag) {
  final match = RegExp(
    "<$tag(?:\\s[^>]*)?>(.*?)</$tag>",
    caseSensitive: false,
    dotAll: true,
  ).firstMatch(xml);
  if (match == null) return "";
  final raw = match
      .group(1)!
      .replaceAllMapped(
        RegExp(r"<!\[CDATA\[(.*?)\]\]>", dotAll: true),
        (match) => match.group(1)!,
      )
      .replaceAll(RegExp(r"<[^>]*>"), " ");
  return _cleanText(_decodeXml(raw));
}

String _decodeXml(String value) {
  return value
      .replaceAll("&amp;", "&")
      .replaceAll("&quot;", '"')
      .replaceAll("&apos;", "'")
      .replaceAll("&#39;", "'")
      .replaceAll("&lt;", "<")
      .replaceAll("&gt;", ">");
}

/// Разбор ответа Open Beauty Facts / Open Food Facts / Open Products Facts.
OnlineProductInfo? parseOpenFacts(
  Map<String, dynamic>? json, {
  String source = "Open Beauty Facts",
}) {
  if (json == null) return null;
  if (json["status"] == 0) return null;
  final product = json["product"];
  if (product is! Map) return null;

  String pick(List<String> keys) {
    for (final key in keys) {
      final value = _cleanText(product[key]);
      if (value.isNotEmpty) return value;
    }
    return "";
  }

  final name = _smartTitle(
    pick([
      "product_name_ru",
      "product_name",
      "product_name_en",
      "generic_name",
    ]),
  );
  if (name.isEmpty) return null;

  final brand = _smartTitle(pick(["brands"]));
  final quantity = pick(["quantity"]);
  final imageUrl = pick([
    "image_front_url",
    "image_url",
    "image_front_small_url",
    "image_small_url",
  ]);
  final categories = pick(["categories"]);
  final categoryParts = categories
      .split(",")
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .take(2)
      .join(", ");
  final description = [
    brand,
    quantity,
    categoryParts,
  ].where((part) => part.isNotEmpty).join(" · ");

  return OnlineProductInfo(
    name: name,
    brand: brand,
    description: _truncate(description, 160),
    quantity: quantity,
    imageUrl: imageUrl,
    category: guessCategory("$name $categories"),
    source: source,
  );
}

/// Разбор ответа поискового endpoint-а Open Facts.
OnlineProductInfo? parseOpenFactsSearch(
  Map<String, dynamic>? json, {
  String source = "Open Beauty Facts",
}) {
  if (json == null) return null;
  final products = json["products"];
  if (products is! List || products.isEmpty) return null;
  final first = products.first;
  if (first is! Map) return null;
  return parseOpenFacts(<String, dynamic>{
    "status": 1,
    "product": first,
  }, source: source);
}

/// Разбор ответа UPCitemdb (trial lookup).
OnlineProductInfo? parseUpcItemDb(Map<String, dynamic>? json) {
  if (json == null || json["code"] != "OK") return null;
  final items = json["items"];
  if (items is! List || items.isEmpty) return null;
  final first = items.first;
  if (first is! Map) return null;

  final title = _smartTitle(_cleanText(first["title"]));
  if (title.isEmpty) return null;

  final brand = _smartTitle(_cleanText(first["brand"]));
  final description = _cleanText(first["description"]);
  final categoryText = _cleanText(first["category"]);
  final images = first["images"];
  var imageUrl = "";
  if (images is List) {
    for (final image in images) {
      final value = _cleanText(image);
      if (value.isNotEmpty) {
        imageUrl = value;
        break;
      }
    }
  }
  if (imageUrl.isEmpty) {
    for (final key in ["image", "image_url", "thumbnail", "image_thumbnail"]) {
      final value = _cleanText(first[key]);
      if (value.isNotEmpty) {
        imageUrl = value;
        break;
      }
    }
  }

  final parts = <String>[
    if (brand.isNotEmpty && !title.toLowerCase().contains(brand.toLowerCase()))
      brand,
    if (description.isNotEmpty &&
        description.toLowerCase() != title.toLowerCase())
      description,
    if (categoryText.isNotEmpty) categoryText,
  ];

  return OnlineProductInfo(
    name: title,
    brand: brand,
    description: _truncate(parts.join(" · "), 160),
    imageUrl: imageUrl,
    category: guessCategory("$title $categoryText $description"),
    source: "UPCitemdb",
  );
}

/// Определяет категорию товара по названию/описанию.
Category guessCategory(String text) {
  final value = text.toLowerCase();
  const perfume = [
    "perfume",
    "parfum",
    "fragrance",
    "mist",
    "eau de",
    "cologne",
    "spray",
    "парфюм",
    "духи",
    "спрей",
    "туалетн",
  ];
  const pajamas = [
    "pajama",
    "pyjama",
    "sleepwear",
    "nightgown",
    "lingerie",
    "robe",
    "пижам",
    "халат",
    "ночнуш",
    "бельё",
    "белье",
  ];
  const skincare = [
    "lotion",
    "cream",
    "cleanser",
    "serum",
    "scrub",
    "wash",
    "shower",
    "moistur",
    "lip",
    "soap",
    "body butter",
    "body oil",
    "skincare",
    "skin care",
    "крем",
    "лосьон",
    "гель",
    "уход",
    "маск",
    "бальзам",
    "мыло",
  ];
  for (final word in perfume) {
    if (value.contains(word)) return Category.perfume;
  }
  for (final word in pajamas) {
    if (value.contains(word)) return Category.pajamas;
  }
  for (final word in skincare) {
    if (value.contains(word)) return Category.skincare;
  }
  return Category.perfume;
}

String _cleanText(Object? value) => value == null
    ? ""
    : value
          .toString()
          .replaceAll(RegExp(r"\s+"), " ")
          .replaceAll("\u00a0", " ")
          .trim();

String _truncate(String value, int maxLength) {
  if (value.length <= maxLength) return value;
  return "${value.substring(0, maxLength - 1).trimRight()}…";
}

/// Приводит НАПИСАННОЕ КАПСОМ название к обычному виду: «BARE VANILLA» → «Bare Vanilla».
String _smartTitle(String value) {
  if (value.isEmpty) return value;
  final letters = value.replaceAll(RegExp(r"[^A-Za-zА-Яа-яЁё]"), "");
  if (letters.isEmpty) return value;
  final hasLower = letters != letters.toUpperCase();
  final hasUpper = letters != letters.toLowerCase();
  if (hasLower || !hasUpper) return value;
  return value
      .toLowerCase()
      .split(" ")
      .map(
        (word) =>
            word.isEmpty ? word : word[0].toUpperCase() + word.substring(1),
      )
      .join(" ");
}
