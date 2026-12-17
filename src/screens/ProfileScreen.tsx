import { useState } from "react";
import { useAppStore } from "../state/AppStore";
import type { Navigate } from "../navigation";
import { Badge, Button, Card, TopBar } from "../ui/kit";
import { Icon, type IconName } from "../ui/Icon";
import { formatMoney, formatQty, pluralRu } from "../domain/pricing";
import { resetDatabase } from "../db/driver";
import { ensureSeedData } from "../db/seed";
import { loadSettings } from "../db/repositories/settings";

export default function ProfileScreen({ navigate }: { navigate: Navigate }) {
  const { settings, summary, products, orders, operations, backend, db, refresh, toast } =
    useAppStore();
  const [busy, setBusy] = useState(false);

  const menu: { icon: IconName; label: string; hint: string; onClick: () => void }[] = [
    {
      icon: "settings",
      label: "Параметры расчёта",
      hint: `${formatMoney(settings.fxRateToUzs)} · ${formatMoney(settings.logisticsRatePerKg)}/кг`,
      onClick: () => navigate({ name: "settings" }),
    },
    {
      icon: "download",
      label: "Экспорт и импорт базы",
      hint: "Резервная копия в JSON",
      onClick: () => navigate({ name: "backup" }),
    },
    {
      icon: "shield",
      label: "О приложении",
      hint: backend === "native" ? "SQLite на устройстве" : "SQLite WASM · превью",
      onClick: () => navigate({ name: "about" }),
    },
  ];

  async function restoreDemo() {
    if (!db) return;
    const confirmed = window.confirm(
      "Сбросить локальную базу и загрузить демо-данные? Текущие товары и операции будут удалены.",
    );
    if (!confirmed) return;
    setBusy(true);
    try {
      await resetDatabase();
      const fresh = await loadSettings(db);
      await ensureSeedData(db, { ...fresh, seededAt: null });
      await refresh();
      toast("База сброшена · демо-данные загружены");
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось сбросить базу");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <div className="flex items-center rounded-[24px] border border-[#E9E1DC] bg-white p-4">
        <div className="grid h-14 w-14 place-items-center rounded-full bg-[#F4E4E8] text-lg font-semibold text-[#A2596C]">
          {settings.managerName
            .split(" ")
            .map((word) => word[0])
            .join("")
            .slice(0, 2)}
        </div>
        <div className="ml-4 min-w-0">
          <p className="truncate text-[15px] font-semibold">{settings.managerName}</p>
          <p className="mt-1 text-[10px] text-[#9A918B]">Менеджер склада · {settings.warehouse}</p>
        </div>
      </div>

      <div className="mt-3 grid grid-cols-3 gap-2">
        <Card className="p-3 text-center">
          <p className="text-[16px] font-semibold">{products.length}</p>
          <p className="mt-0.5 text-[9px] text-[#9B918B]">
            {pluralRu(products.length, ["товар", "товара", "товаров"])}
          </p>
        </Card>
        <Card className="p-3 text-center">
          <p className="text-[16px] font-semibold">{orders.length}</p>
          <p className="mt-0.5 text-[9px] text-[#9B918B]">
            {pluralRu(orders.length, ["заказ", "заказа", "заказов"])}
          </p>
        </Card>
        <Card className="p-3 text-center">
          <p className="text-[16px] font-semibold">{operations.length}</p>
          <p className="mt-0.5 text-[9px] text-[#9B918B]">
            {pluralRu(operations.length, ["операция", "операции", "операций"])}
          </p>
        </Card>
      </div>

      <Card className="mt-3 p-4">
        <div className="flex items-center justify-between">
          <div>
            <p className="text-[9px] font-semibold tracking-[0.1em] text-[#A7837D] uppercase">
              Склад
            </p>
            <p className="mt-1 text-[13px] font-semibold">{formatMoney(summary.stockValue)}</p>
            <p className="mt-0.5 text-[9.5px] text-[#9B918B]">
              {formatQty(summary.stockQty)} шт. · резерв {formatQty(summary.reservedQty)} шт.
            </p>
          </div>
          <div className="text-right">
            <p className="text-[9px] text-[#9B918B]">Розница</p>
            <p className="mt-1 text-[13px] font-semibold text-[#A2596C]">
              {formatMoney(summary.retailValue)}
            </p>
          </div>
        </div>
      </Card>

      <p className="section-kicker mt-7">Настройки</p>
      <h2 className="section-title mb-3">Рабочее пространство</h2>

      <div className="overflow-hidden rounded-[22px] border border-[#ECE5E0] bg-white">
        {menu.map((item, index) => (
          <button
            key={item.label}
            type="button"
            onClick={item.onClick}
            className={`flex w-full items-center gap-3 px-4 py-4 text-left transition active:bg-[#FBF7F4] ${
              index > 0 ? "border-t border-[#F3EDE9]" : ""
            }`}
          >
            <span className="grid h-9 w-9 place-items-center rounded-xl bg-[#F7EFEC] text-[#A2596C]">
              <Icon name={item.icon} size={17} />
            </span>
            <span className="min-w-0 flex-1">
              <span className="block text-[12.5px] font-semibold">{item.label}</span>
              <span className="mt-0.5 block truncate text-[9.5px] text-[#9B918B]">{item.hint}</span>
            </span>
            <Icon name="arrow" size={16} className="text-[#B2A8A2]" />
          </button>
        ))}
      </div>

      <div className="mt-4 flex items-center justify-between rounded-[18px] border border-[#EEE7E2] bg-[#FBF7F4] px-4 py-3">
        <div className="flex items-center gap-2">
          <Icon name="box" size={15} className="text-[#8C817B]" />
          <p className="text-[10px] text-[#8C817B]">
            {backend === "native" ? "Нативный SQLite" : "SQLite (WASM)"}
          </p>
        </div>
        <Badge tone="green">локально</Badge>
      </div>

      <Button
        full
        variant="outline"
        className="mt-4"
        onClick={restoreDemo}
        disabled={busy}
      >
        {busy ? "Сбрасываем…" : "Сбросить и загрузить демо-данные"}
      </Button>

      <p className="mt-6 text-center text-[9px] leading-4 text-[#AFA49E]">
        Victoria’s Secret Inventory · работает без интернета
        <br />
        Все данные хранятся в SQLite на этом устройстве
      </p>
    </div>
  );
}
