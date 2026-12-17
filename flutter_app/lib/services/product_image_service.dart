import "dart:async";
import "dart:convert";
import "dart:io";
import "dart:math";
import "dart:typed_data";

import "package:path/path.dart" as p;

import "../data/app_database.dart";

/// Определяет расширение изображения по сигнатуре файла (магическим байтам).
/// Возвращает `null`, если формат не поддерживается.
String? sniffImageExtension(List<int> bytes) {
  if (bytes.length >= 3 && bytes[0] == 0xFF && bytes[1] == 0xD8 && bytes[2] == 0xFF) return "jpg";
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A) {
    return "png";
  }
  if (bytes.length >= 6 &&
      bytes[0] == 0x47 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x38 &&
      (bytes[4] == 0x37 || bytes[4] == 0x39) &&
      bytes[5] == 0x61) {
    return "gif";
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return "webp";
  }
  if (bytes.length >= 2 && bytes[0] == 0x42 && bytes[1] == 0x4D) return "bmp";
  return null;
}

/// Приводит введённую пользователем ссылку к `http`/`https` URI.
/// Если схема не указана, подставляется `https://`.
Uri? normalizeImageUrl(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return null;
  if (value.startsWith("//")) value = "https:$value";
  if (!RegExp(r"^[a-zA-Z][a-zA-Z0-9+.-]*://").hasMatch(value)) {
    value = "https://$value";
  }
  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty) return null;
  final scheme = uri.scheme.toLowerCase();
  if (scheme != "http" && scheme != "https") return null;
  return uri;
}

String _decodeHtmlEntities(String input) {
  var text = input
      .replaceAll("&amp;", "&")
      .replaceAll("&quot;", "\"")
      .replaceAll("&#39;", "'")
      .replaceAll("&apos;", "'")
      .replaceAll("&lt;", "<")
      .replaceAll("&gt;", ">");
  text = text.replaceAllMapped(RegExp(r"&#(x?[0-9a-fA-F]+);"), (match) {
    final raw = match.group(1)!;
    final isHex = raw.startsWith("x") || raw.startsWith("X");
    final code = isHex ? int.tryParse(raw.substring(1), radix: 16) : int.tryParse(raw);
    if (code == null || code <= 0 || code > 0x10FFFF) return match.group(0)!;
    return String.fromCharCode(code);
  });
  return text;
}

Map<String, String> _parseTagAttributes(String tag) {
  final attrs = <String, String>{};
  final pattern = RegExp(
    r'''([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))''',
  );
  for (final match in pattern.allMatches(tag)) {
    final key = match.group(1)!.toLowerCase();
    final value = match.group(2) ?? match.group(3) ?? match.group(4) ?? "";
    attrs[key] = value;
  }
  return attrs;
}

Uri? _resolveImageCandidate(String raw, Uri baseUri) {
  final value = _decodeHtmlEntities(raw).trim();
  if (value.isEmpty) return null;
  final lower = value.toLowerCase();
  if (lower.startsWith("data:") || lower.startsWith("javascript:") || lower.startsWith("blob:")) {
    return null;
  }
  try {
    final resolved = baseUri.resolve(value);
    final scheme = resolved.scheme.toLowerCase();
    if ((scheme != "http" && scheme != "https") || resolved.host.isEmpty) return null;
    return resolved;
  } catch (_) {
    return null;
  }
}

/// Ищет главное изображение товара в HTML-странице:
/// `og:image` / `og:image:secure_url` / `twitter:image` / `link[rel=image_src]`,
/// а если их нет — первую подходящую картинку `<img src=...>`.
Uri? extractImageUrlFromHtml(String html, Uri baseUri) {
  Uri? ogImage;
  Uri? twitterImage;
  Uri? linkImage;

  final metaPattern = RegExp(r'''<meta\b(?:[^>"']|"[^"]*"|'[^']*')*>''', caseSensitive: false);
  for (final match in metaPattern.allMatches(html)) {
    final attrs = _parseTagAttributes(match.group(0)!);
    final key = (attrs["property"] ?? attrs["name"] ?? attrs["itemprop"] ?? "").toLowerCase().trim();
    final content = attrs["content"];
    if (content == null || content.trim().isEmpty) continue;

    if (key == "og:image:secure_url") {
      final candidate = _resolveImageCandidate(content, baseUri);
      if (candidate != null) return candidate;
    } else if (key == "og:image" || key == "og:image:url") {
      ogImage ??= _resolveImageCandidate(content, baseUri);
    } else if (key == "twitter:image" || key == "twitter:image:src") {
      twitterImage ??= _resolveImageCandidate(content, baseUri);
    }
  }
  if (ogImage != null) return ogImage;
  if (twitterImage != null) return twitterImage;

  final linkPattern = RegExp(r'''<link\b(?:[^>"']|"[^"]*"|'[^']*')*>''', caseSensitive: false);
  for (final match in linkPattern.allMatches(html)) {
    final attrs = _parseTagAttributes(match.group(0)!);
    final rel = (attrs["rel"] ?? "").toLowerCase();
    if (!rel.split(RegExp(r"\s+")).contains("image_src")) continue;
    final href = attrs["href"];
    if (href == null) continue;
    linkImage ??= _resolveImageCandidate(href, baseUri);
  }
  if (linkImage != null) return linkImage;

  final imgPattern = RegExp(r'''<img\b(?:[^>"']|"[^"]*"|'[^']*')*>''', caseSensitive: false);
  for (final match in imgPattern.allMatches(html)) {
    final attrs = _parseTagAttributes(match.group(0)!);
    final candidate = _resolveImageCandidate(attrs["src"] ?? attrs["data-src"] ?? "", baseUri);
    if (candidate != null) return candidate;
  }
  return null;
}

/// Загрузка, проверка и хранение фото товара в папке приложения.
///
/// Сами файлы лежат в `<папка базы>/product-images`, а в базе хранится путь к ним.
class ProductImageService {
  ProductImageService(this._basePath);

  ProductImageService.forDatabase(AppDatabase database) : _basePath = database.databasesPath;

  static const String folderName = "product-images";
  static const int maxImageBytes = 20 * 1024 * 1024;
  static const int maxHtmlBytes = 2 * 1024 * 1024;
  static const Duration networkTimeout = Duration(seconds: 15);
  static const String _userAgent =
      "Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 (KHTML, like Gecko) "
      "Chrome/120.0.0.0 Mobile Safari/537.36";

  final Future<String> Function() _basePath;

  Future<Directory> _imageDir() async {
    final base = await _basePath();
    final dir = Directory(p.join(base, folderName));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  String _newFileName(String extension) {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final suffix = Random().nextInt(0x7FFFFFFF).toRadixString(36);
    return "img_${stamp}_$suffix.$extension";
  }

  /// Сохраняет байты изображения в постоянную папку приложения.
  Future<String> saveBytes(Uint8List bytes) async {
    if (bytes.isEmpty) throw Exception("Файл изображения пустой");
    if (bytes.length > maxImageBytes) {
      throw Exception("Изображение слишком большое (максимум ${maxImageBytes ~/ (1024 * 1024)} МБ)");
    }
    final extension = sniffImageExtension(bytes);
    if (extension == null) {
      throw Exception("Формат изображения не поддерживается. Нужен JPG, PNG, WebP, GIF или BMP");
    }
    final dir = await _imageDir();
    final file = File(p.join(dir.path, _newFileName(extension)));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  /// Удаляет только файлы, созданные этим сервисом (внутри `product-images`).
  Future<void> deleteManaged(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final base = await _basePath();
      final dirPath = p.normalize(p.join(base, folderName));
      final target = p.normalize(path);
      if (!p.isWithin(dirPath, target)) return;
      final file = File(target);
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Не критично: файл мог быть уже удалён.
    }
  }

  Future<void> clearAll() async {
    try {
      final dir = await _imageDir();
      if (!await dir.exists()) return;
      await for (final entity in dir.list()) {
        if (entity is File) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }

  /// Скачивает фото по ссылке. Поддерживается как прямая ссылка на картинку,
  /// так и ссылка на страницу товара (ищем `og:image` / `twitter:image`).
  Future<String> downloadFromUrl(String rawUrl) async {
    final uri = normalizeImageUrl(rawUrl);
    if (uri == null) {
      throw Exception("Некорректная ссылка. Укажите адрес страницы или картинки, например https://…");
    }
    final client = HttpClient()
      ..connectionTimeout = networkTimeout
      ..idleTimeout = networkTimeout
      ..userAgent = _userAgent;
    try {
      final first = await _fetch(
        client,
        uri,
        maxBytes: maxHtmlBytes,
        truncate: true,
        accept: "text/html,application/xhtml+xml,image/webp,image/png,image/jpeg,image/*,*/*;q=0.8",
      );
      if (first.bytes.isEmpty) throw Exception("Сайт вернул пустой ответ");

      final declaredImage = first.contentType?.startsWith("image/") ?? false;
      if (declaredImage) return saveBytes(first.bytes);
      if (sniffImageExtension(first.bytes) != null) {
        // Сервер не указал тип картинки, и при обрезке HTML-лимита файл мог обрезаться.
        if (!first.truncated) return saveBytes(first.bytes);
        final full = await _fetch(
          client,
          first.finalUri,
          maxBytes: maxImageBytes,
          truncate: false,
          accept: "image/webp,image/png,image/jpeg,image/*,*/*;q=0.8",
        );
        return saveBytes(full.bytes);
      }

      final prefix = first.bytes.length > 1024 ? first.bytes.sublist(0, 1024) : first.bytes;
      final head = latin1.decode(prefix, allowInvalid: true).toLowerCase();
      final looksLikeHtml =
          (first.contentType?.contains("html") ?? false) ||
          head.contains("<html") ||
          head.contains("<!doctype") ||
          head.contains("<meta") ||
          head.contains("<img");
      if (!looksLikeHtml) {
        throw Exception("По ссылке не изображение и не страница товара");
      }

      final html = utf8.decode(first.bytes, allowMalformed: true);
      final imageUri = extractImageUrlFromHtml(html, first.finalUri);
      if (imageUri == null) {
        throw Exception(
          "На странице не найдено фото товара. Попробуйте скопировать прямую ссылку на картинку.",
        );
      }

      final second = await _fetch(
        client,
        imageUri,
        maxBytes: maxImageBytes,
        truncate: false,
        accept: "image/webp,image/png,image/jpeg,image/*,*/*;q=0.8",
        referer: first.finalUri.toString(),
      );
      if (second.bytes.isEmpty) throw Exception("Не удалось загрузить изображение с сайта");
      return saveBytes(second.bytes);
    } on TimeoutException {
      throw Exception("Сайт не ответил вовремя. Проверьте интернет и попробуйте ещё раз.");
    } on HandshakeException {
      throw Exception("Не удалось установить защищённое соединение с сайтом");
    } on SocketException {
      throw Exception("Не удалось подключиться к сайту. Проверьте интернет и ссылку.");
    } on HttpException {
      throw Exception("Ошибка при загрузке с сайта. Попробуйте ещё раз.");
    } finally {
      client.close(force: true);
    }
  }

  Future<({Uint8List bytes, String? contentType, Uri finalUri, bool truncated})> _fetch(
    HttpClient client,
    Uri uri, {
    required int maxBytes,
    required bool truncate,
    required String accept,
    String? referer,
  }) async {
    final request = await client.getUrl(uri).timeout(networkTimeout);
    request.followRedirects = true;
    request.maxRedirects = 5;
    request.headers.set(HttpHeaders.userAgentHeader, _userAgent);
    request.headers.set(HttpHeaders.acceptHeader, accept);
    request.headers.set(HttpHeaders.acceptLanguageHeader, "ru-RU,ru;q=0.9,en-US;q=0.8,en;q=0.7");
    if (referer != null) request.headers.set(HttpHeaders.refererHeader, referer);

    final response = await request.close().timeout(networkTimeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      await response.drain<void>();
      throw Exception("Сайт ответил ошибкой ${response.statusCode}");
    }

    var finalUri = uri;
    for (final redirect in response.redirects) {
      final location = redirect.location.toString();
      if (location.isEmpty) continue;
      finalUri = finalUri.resolve(location);
    }

    final contentType = response.headers.contentType?.mimeType.toLowerCase();
    // Если сервер сразу отдаёт картинку, ограничение — размер изображения,
    // а не страницы; обрезать изображение нельзя.
    final isImageResponse = contentType?.startsWith("image/") ?? false;
    final limit = isImageResponse ? maxImageBytes : maxBytes;
    final canTruncate = isImageResponse ? false : truncate;

    final builder = BytesBuilder(copy: false);
    var truncated = false;
    await for (final chunk in response.timeout(networkTimeout)) {
      if (builder.length + chunk.length > limit) {
        if (canTruncate) {
          truncated = true;
          break;
        }
        throw Exception("Файл слишком большой (максимум ${limit ~/ (1024 * 1024)} МБ)");
      }
      builder.add(chunk);
    }
    return (
      bytes: builder.takeBytes(),
      contentType: contentType,
      finalUri: finalUri,
      truncated: truncated,
    );
  }
}
