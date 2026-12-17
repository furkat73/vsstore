import { Capacitor } from "@capacitor/core";

export const isNativePlatform = (): boolean => Capacitor.isNativePlatform();

/**
 * Сканирование штрихкода камерой Android через @capacitor-mlkit/barcode-scanning.
 * В браузере (превью) камера недоступна — там используется ручной ввод
 * и демонстрационное сканирование.
 */
export async function scanBarcodeWithCamera(): Promise<string | null> {
  if (!Capacitor.isNativePlatform()) {
    throw new Error("Камера доступна только в Android-приложении");
  }

  const { BarcodeScanner } = await import("@capacitor-mlkit/barcode-scanning");

  const permissions = await BarcodeScanner.requestPermissions();
  if (permissions.camera !== "granted") {
    throw new Error("Разрешите доступ к камере в настройках Android");
  }

  try {
    const { available } = await BarcodeScanner.isGoogleBarcodeScannerModuleAvailable();
    if (!available) {
      await BarcodeScanner.installGoogleBarcodeScannerModule();
    }
  } catch {
    /* модуль может быть недоступен без Play Services — пробуем scan() */
  }

  const result = await BarcodeScanner.scan();

  const value = result.barcodes.find((barcode) => barcode.rawValue)?.rawValue;
  return value ?? null;
}
