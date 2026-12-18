/// Оставляет только цифры, убирает пробелы, дефисы и служебные символы.
String normalizeBarcode(String? raw) {
  final value = (raw ?? "").replaceAll(RegExp("[\u200b\ufeff\r\n\t]"), "").trim();
  if (value.isEmpty) return "";
  final compact = value.replaceAll(RegExp(r"[\s\u00a0-]+"), "");
  return RegExp(r"^\d+$").hasMatch(compact) ? compact : value;
}

/// Варианты одного и того же кода: UPC-A ↔ EAN-13, лишние нули GTIN-14,
/// а также исходная строка (товар мог быть сохранён до нормализации).
List<String> barcodeCandidates(String? raw) {
  final base = normalizeBarcode(raw);
  final trimmed = (raw ?? "").trim();
  final result = <String>{};

  void add(String value) {
    final normalized = normalizeBarcode(value);
    if (normalized.isNotEmpty) result.add(normalized);
  }

  add(base);
  if (trimmed.isNotEmpty) result.add(trimmed);

  if (base.length == 12) {
    add("0$base");
  } else if (base.length == 13 && base.startsWith("0")) {
    add(base.substring(1));
  } else if (base.length > 13) {
    var current = base;
    while (current.length > 12 && current.startsWith("0")) {
      current = current.substring(1);
      add(current);
    }
  }
  if (base.length == 8) {
    add("00000$base");
    add("0$base");
  }

  return result.toList();
}

/// Короткая человекочитаемая форма: UPC-A показываем группами цифр.
String formatBarcode(String raw) {
  final code = normalizeBarcode(raw);
  if (code.isEmpty) return "—";
  if (code.length == 12) return "${code[0]} ${code.substring(1, 6)} ${code.substring(6, 11)} ${code[11]}";
  return code;
}
