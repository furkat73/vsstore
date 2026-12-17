/**
 * Штрихкоды в реальной жизни приходят в разных видах:
 * сканер и ML Kit могут вернуть EAN-13 с ведущим нулём, UPC-A без него,
 * с пробелами, дефисами или символом возврата каретки в конце.
 * Поэтому код нормализуется, а поиск идёт по всем равнозначным вариантам.
 */

/** Оставляет только цифры, убирает пробелы, дефисы и служебные символы. */
export function normalizeBarcode(raw: string | null | undefined): string {
  const value = (raw ?? "").replace(/[\u200b\ufeff\r\n\t]/g, "").trim();
  if (!value) return "";
  const compact = value.replace(/[\s\u00a0-]+/g, "");
  return /^\d+$/.test(compact) ? compact : value;
}

/**
 * Варианты одного и того же кода:
 *  - «0667560179432» (EAN-13) и «667560179432» (UPC-A) — один товар;
 *  - лишние ведущие нули GTIN-14;
 *  - исходная строка, если товар был сохранён до нормализации.
 */
export function barcodeCandidates(raw: string | null | undefined): string[] {
  const base = normalizeBarcode(raw);
  const trimmed = (raw ?? "").trim();
  const result = new Set<string>();

  const add = (value: string) => {
    const normalized = normalizeBarcode(value);
    if (normalized) result.add(normalized);
  };

  add(base);
  if (trimmed) result.add(trimmed);

  const addLeadingZeroFreed = (code: string) => {
    let current = code;
    while (current.length > 12 && current.startsWith("0")) {
      current = current.slice(1);
      add(current);
    }
  };

  addLeadingZeroFreed(base);

  if (base.length === 12) add(`0${base}`);
  if (base.length === 8) {
    // EAN-8 иногда печатается как UPC-E с восстановленными нулями
    add(`00000${base}`);
    add(`0${base}`);
  }

  return [...result];
}

/** Короткая человекочитаемая форма: EAN-13/UPC-A можно показывать как есть. */
export function formatBarcode(raw: string): string {
  const code = normalizeBarcode(raw);
  if (!code) return "—";
  if (code.length === 12) return `${code[0]} ${code.slice(1, 6)} ${code.slice(6, 11)} ${code[11]}`;
  if (code.length === 13) return code;
  return code;
}
