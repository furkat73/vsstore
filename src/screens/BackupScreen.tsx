import { useRef, useState } from "react";
import { useAppStore } from "../state/AppStore";
import { Button, Card, TopBar } from "../ui/kit";
import { Icon } from "../ui/Icon";
import {
  exportBackup,
  importBackup,
  readFileAsText,
  saveBackupFile,
  type ImportSummary,
} from "../services/backup";
import { isNativePlatform } from "../services/scanner";

export default function BackupScreen({ goBack }: { goBack: () => void }) {
  const { db, refresh, toast, summary, products, orders, operations } = useAppStore();
  const inputRef = useRef<HTMLInputElement | null>(null);
  const [busy, setBusy] = useState(false);
  const [lastExport, setLastExport] = useState<string | null>(null);
  const [lastImport, setLastImport] = useState<ImportSummary | null>(null);

  async function handleExport() {
    if (!db) return;
    setBusy(true);
    try {
      const payload = await exportBackup(db);
      const target = await saveBackupFile(payload);
      setLastExport(target);
      toast(
        isNativePlatform()
          ? "Копия сохранена в Documents"
          : `Файл ${target} сохранён на устройство`,
      );
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось экспортировать базу");
    } finally {
      setBusy(false);
    }
  }

  async function handleFile(file: File) {
    if (!db) return;
    setBusy(true);
    try {
      const content = await readFileAsText(file);
      const confirmed = window.confirm(
        "Импорт заменит все текущие товары, заказы и операции данными из файла. Продолжить?",
      );
      if (!confirmed) return;
      const result = await importBackup(db, content);
      setLastImport(result);
      await refresh();
      toast(`Импорт завершён · товаров: ${result.products}`);
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось импортировать базу");
    } finally {
      setBusy(false);
      if (inputRef.current) inputRef.current.value = "";
    }
  }

  return (
    <div>
      <TopBar title="Резервная копия" subtitle="Экспорт и импорт" onBack={goBack} />

      <Card className="p-4">
        <div className="flex items-center gap-3">
          <span className="grid h-11 w-11 place-items-center rounded-xl bg-[#FBE8EC] text-[#B95F76]">
            <Icon name="file" size={20} />
          </span>
          <div className="min-w-0 flex-1">
            <p className="text-[12.5px] font-semibold">Текущая база</p>
            <p className="mt-0.5 text-[9.5px] text-[#9B918B]">
              {products.length} товаров · {orders.length} заказов · {operations.length} операций
            </p>
          </div>
          <span className="text-[10px] font-semibold text-[#4E8C78]">
            {summary.stockQty} шт.
          </span>
        </div>

        <div className="mt-3 border-t border-[#F3EDE9] pt-3">
          <Button full icon="download" onClick={handleExport} disabled={busy}>
            {busy ? "Готовим файл…" : "Экспортировать базу в JSON"}
          </Button>
          {lastExport && (
            <p className="mt-2 break-all text-center font-mono text-[9px] text-[#A79C95]">
              {lastExport}
            </p>
          )}
          <p className="mt-2 text-[9px] leading-4 text-[#A79C95]">
            {isNativePlatform()
              ? "Файл сохраняется в Documents/victoria-backups и открывается системным меню «Поделиться» — отправьте его на другой телефон."
              : "Файл скачивается браузером. На Android копия пишется в Documents и доступна через «Поделиться»."}
          </p>
        </div>
      </Card>

      <Card className="mt-3 p-4">
        <div className="flex items-center gap-3">
          <span className="grid h-11 w-11 place-items-center rounded-xl bg-[#E7EDF9] text-[#5778AD]">
            <Icon name="refresh" size={20} />
          </span>
          <div className="min-w-0 flex-1">
            <p className="text-[12.5px] font-semibold">Восстановить из файла</p>
            <p className="mt-0.5 text-[9.5px] text-[#9B918B]">
              Перенос данных между телефонами
            </p>
          </div>
        </div>

        <input
          ref={inputRef}
          type="file"
          accept="application/json,.json"
          className="hidden"
          onChange={(event) => {
            const file = event.target.files?.[0];
            if (file) void handleFile(file);
          }}
        />

        <Button
          full
          variant="outline"
          icon="file"
          className="mt-3"
          onClick={() => inputRef.current?.click()}
          disabled={busy}
        >
          Выбрать JSON-файл
        </Button>

        {lastImport && (
          <div className="mt-3 rounded-[14px] bg-[#F1F8F4] px-3 py-2.5">
            <p className="flex items-center gap-1.5 text-[10px] font-semibold text-[#4E8C78]">
              <Icon name="check" size={12} /> Импорт выполнен
            </p>
            <p className="mt-1 text-[9.5px] leading-4 text-[#7E9A8D]">
              Товаров: {lastImport.products} · заказов: {lastImport.orders} · операций:{" "}
              {lastImport.operations}
            </p>
          </div>
        )}

        <p className="mt-2 flex items-start gap-1.5 text-[9px] leading-4 text-[#A79C95]">
          <Icon name="alert" size={12} className="mt-0.5 shrink-0" />
          Импорт полностью заменяет локальную базу. Перед восстановлением сделайте экспорт текущих
          данных.
        </p>
      </Card>

      <Card className="mt-3 p-4">
        <p className="text-[10px] font-semibold text-[#4A423E]">Формат копии</p>
        <p className="mt-1 text-[9.5px] leading-4 text-[#9B918B]">
          JSON содержит все таблицы SQLite: settings, products, orders, order_lines, operations,
          operation_lines. Файл можно хранить в облаке или передать через мессенджер.
        </p>
      </Card>
    </div>
  );
}
