import type { CapacitorConfig } from "@capacitor/cli";

/**
 * Конфигурация нативного Android-приложения.
 * Веб-сборка (dist) упаковывается в WebView, плагины дают доступ
 * к SQLite, камере (ML Kit), файловой системе и системному «Поделиться».
 */
const config: CapacitorConfig = {
  appId: "com.madistore.victoriainventory",
  appName: "VS Inventory",
  webDir: "dist",
  android: {
    allowMixedContent: false,
    backgroundColor: "#FBFAF8",
  },
  plugins: {
    CapacitorSQLite: {
      androidIsEncryption: false,
    },
  },
};

export default config;
