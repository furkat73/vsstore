import { defineConfig } from "vitest/config";

export default defineConfig({
  test: {
    environment: "node",
    include: ["src/**/*.test.ts"],
    testTimeout: 20000,
    // sql.js — WASM в одном процессе; параллельные воркеры на части машин
    // (и в CI с ограниченной памятью) падают, поэтому файлы идут по очереди.
    fileParallelism: false,
    maxWorkers: 1,
  },
});
