import "package:flutter_test/flutter_test.dart";
import "package:victoria_inventory/domain/barcode.dart";

void main() {
  group("Нормализация штрихкодов", () {
    test("убирает пробелы и дефисы", () {
      expect(normalizeBarcode(" 0800074212817 "), "0800074212817");
      expect(normalizeBarcode("0-80007-42128-17"), "0800074212817");
      expect(normalizeBarcode(""), "");
      expect(normalizeBarcode(null), "");
    });

    test("не ломает нечисловые коды", () {
      expect(normalizeBarcode("VS-001"), "VS-001");
    });

    test("candidates добавляет варианты UPC-A / EAN-13", () {
      final candidates = barcodeCandidates("0800074212817");
      expect(candidates, contains("0800074212817"));
      expect(candidates, contains("800074212817"));
    });

    test("candidates для UPC-A добавляет ведущий ноль", () {
      final candidates = barcodeCandidates("800074212817");
      expect(candidates, contains("800074212817"));
      expect(candidates, contains("0800074212817"));
    });

    test("код находится по любому варианту", () {
      final codes = barcodeCandidates("0667560179432");
      final found = codes.any((code) => code == "0667560179432");
      expect(found, true);
    });
  });
}
