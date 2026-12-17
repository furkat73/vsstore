import { useMemo } from "react";
import { useAppStore } from "../state/AppStore";
import type { Navigate } from "../navigation";
import { HERO_IMAGE } from "../navigation";
import { Badge, Button, Card, EmptyState, ProgressBar, SectionHeading } from "../ui/kit";
import { Icon, type IconName } from "../ui/Icon";
import {
  categoryLabel,
  OPERATION_META,
  OPERATION_STATUS_META,
  type OperationKind,
} from "../domain/types";
import { formatDate, formatMoney, formatQty, formatWeight } from "../domain/pricing";

export default function HomeScreen({ navigate }: { navigate: Navigate }) {
  const { settings, products, operations, summary, orderCounts, operationCounts, ready } =
    useAppStore();

  const lowStock = useMemo(
    () =>
      products
        .filter((product) => product.stockQty - product.reservedQty <= 3)
        .sort((a, b) => a.stockQty - b.stockQty)
        .slice(0, 3),
    [products],
  );

  const activeOrders = orderCounts.draft + orderCounts.sent + orderCounts.confirmed;
  const recent = operations.slice(0, 4);
  const freeQty = Math.max(0, summary.stockQty - summary.reservedQty);

  const processTiles: { kind: OperationKind; title: string; subtitle: string; route?: () => void }[] = [
    {
      kind: "receipt",
      title: "Приход",
      subtitle: `${operationCounts.receipt.open} ожидает`,
    },
    {
      kind: "sale",
      title: "Продажа",
      subtitle: `${operationCounts.sale.open} в работе`,
    },
    {
      kind: "pick",
      title: "Сборка",
      subtitle: `${operationCounts.pick.open} в работе`,
    },
    {
      kind: "shipment",
      title: "Отгрузка",
      subtitle: `${operationCounts.shipment.open} готово`,
    },
    {
      kind: "receipt",
      title: "Заказ",
      subtitle: `${activeOrders} активных`,
    },
  ];

  return (
    <div>
      <div className="hero-card relative mt-1 overflow-hidden rounded-[26px] bg-[#332D2A] p-5 text-white">
        <img
          src={HERO_IMAGE}
          alt=""
          className="absolute inset-0 h-full w-full object-cover opacity-45 mix-blend-luminosity"
        />
        <div className="absolute inset-0 bg-gradient-to-r from-[#302724] via-[#3D2E2B]/85 to-transparent" />
        <div className="relative z-10">
          <span className="inline-flex rounded-full bg-white/14 px-3 py-1 text-[10px] font-semibold tracking-[0.12em] uppercase backdrop-blur-md">
            Локальная база · {settings.warehouse}
          </span>
          <p className="mt-4 text-[25px] font-semibold leading-[1.08] tracking-[-0.03em]">
            Всё под контролем
          </p>
          <p className="mt-2 text-[13px] leading-5 text-white/75">
            {summary.productCount} позиций · {formatQty(summary.stockQty)} шт. на складе
          </p>
          <div className="mt-4 flex items-center gap-3">
            <button
              type="button"
              onClick={() => navigate({ name: "operations", kind: "sale" })}
              className="flex items-center gap-2 text-[12px] font-semibold"
            >
              Открыть операции
              <span className="grid h-6 w-6 place-items-center rounded-full bg-white/15">
                <Icon name="arrow" size={14} />
              </span>
            </button>
            <span className="text-[10px] text-white/45">данные только на устройстве</span>
          </div>
        </div>
      </div>

      <div className="mt-4 grid grid-cols-2 gap-2.5">
        <Card className="p-3.5">
          <p className="text-[9px] font-bold tracking-[0.12em] text-[#A7837D] uppercase">
            Себестоимость
          </p>
          <p className="mt-1.5 text-[16px] font-semibold tracking-[-0.02em]">
            {formatMoney(summary.stockValue)}
          </p>
          <p className="mt-1 text-[10px] text-[#9B918B]">склад по средней себестоимости</p>
        </Card>
        <Card className="p-3.5">
          <p className="text-[9px] font-bold tracking-[0.12em] text-[#A7837D] uppercase">
            Свободно
          </p>
          <p className="mt-1.5 text-[16px] font-semibold tracking-[-0.02em]">
            {formatQty(freeQty)} шт.
          </p>
          <p className="mt-1 text-[10px] text-[#9B918B]">
            {formatQty(summary.reservedQty)} шт. зарезервировано
          </p>
        </Card>
      </div>

      <div className="mt-4 rounded-[20px] border border-[#ECE5E0] bg-white p-4">
        <div className="flex items-center justify-between">
          <div>
            <p className="text-[10px] font-semibold text-[#8C817B]">Розничная стоимость склада</p>
            <p className="mt-1 text-[19px] font-semibold tracking-[-0.02em]">
              {formatMoney(summary.retailValue)}
            </p>
          </div>
          <button
            type="button"
            onClick={() => navigate({ name: "products" })}
            className="grid h-10 w-10 place-items-center rounded-full bg-[#FBE8EC] text-[#B95F76]"
            aria-label="Каталог товаров"
          >
            <Icon name="box" size={19} />
          </button>
        </div>
        <div className="mt-3">
          <ProgressBar
            value={summary.retailValue ? (summary.stockValue / summary.retailValue) * 100 : 0}
            tone="green"
          />
        </div>
        <p className="mt-2 text-[10px] text-[#9B918B]">
          Средняя наценка{" "}
          {summary.stockValue > 0
            ? `${Math.round((summary.retailValue / summary.stockValue - 1) * 100)}%`
            : "—"}
        </p>
      </div>

      <SectionHeading
        kicker="Рабочий день"
        title="Процессы"
        action={
          <button
            type="button"
            onClick={() => navigate({ name: "operations" })}
            className="text-[11px] font-semibold text-[#A2596C]"
          >
            Все
          </button>
        }
      />

      <div className="grid grid-cols-2 gap-2.5">
        {processTiles.slice(0, 4).map((tile) => (
          <Card
            key={`${tile.kind}-${tile.title}`}
            className="min-h-[104px] p-4"
            onClick={() => navigate({ name: "operations", kind: tile.kind })}
          >
            <span
              className={`grid h-9 w-9 place-items-center rounded-xl ${
                tile.kind === "receipt"
                  ? "bg-[#FBE8EC] text-[#B95F76]"
                  : tile.kind === "sale"
                    ? "bg-[#FFF0DC] text-[#C07D38]"
                    : tile.kind === "pick"
                      ? "bg-[#E6F1ED] text-[#4E8C78]"
                      : "bg-[#E7EDF9] text-[#5778AD]"
              }`}
            >
              <Icon name={OPERATION_META[tile.kind].icon as IconName} size={18} />
            </span>
            <p className="mt-2.5 text-[14px] font-semibold">{tile.title}</p>
            <p className="mt-0.5 text-[10px] text-[#9A918B]">{tile.subtitle}</p>
          </Card>
        ))}
      </div>

      <Card
        className="mt-2.5 flex min-h-[74px] items-center gap-3 p-4"
        onClick={() => navigate({ name: "operations", kind: "shipment" })}
      >
        <span className="grid h-10 w-10 place-items-center rounded-xl bg-[#F1EEEB] text-[#7B716B]">
          <Icon name="truck" size={19} />
        </span>
        <div className="flex-1">
          <p className="text-[14px] font-semibold">Отгрузка</p>
          <p className="mt-0.5 text-[10px] text-[#9A918B]">
            {operationCounts.shipment.open} в работе · {operationCounts.shipment.done} завершено
          </p>
        </div>
        <Icon name="arrow" size={17} className="text-[#B2A8A2]" />
      </Card>

      {lowStock.length > 0 && (
        <>
          <SectionHeading kicker="Остатки" title="Пора пополнить" />
          <div className="space-y-2">
            {lowStock.map((product) => (
              <Card
                key={product.id}
                className="flex items-center gap-3 p-3.5"
                onClick={() => navigate({ name: "product", id: product.id })}
              >
                <span className="grid h-9 w-9 place-items-center rounded-xl bg-[#FFF0DC] text-[#C07D38]">
                  <Icon name="alert" size={17} />
                </span>
                <div className="min-w-0 flex-1">
                  <p className="truncate text-[13px] font-semibold">{product.name}</p>
                  <p className="mt-0.5 text-[10px] text-[#9B918B]">
                    {categoryLabel(product.category)} · {formatWeight(product.weightKg)}
                  </p>
                </div>
                <Badge tone={product.stockQty === 0 ? "rose" : "amber"}>
                  {formatQty(product.stockQty)} шт.
                </Badge>
              </Card>
            ))}
          </div>
        </>
      )}

      <SectionHeading
        kicker="Движение"
        title="Последние операции"
        action={
          <button
            type="button"
            onClick={() => navigate({ name: "operations" })}
            className="text-[11px] font-semibold text-[#A2596C]"
          >
            Все
          </button>
        }
      />

      {recent.length === 0 ? (
        <EmptyState
          title={ready ? "Операций пока нет" : "Загружаем базу…"}
          text="Создайте заказ или приход — операции появятся здесь."
        />
      ) : (
        <div className="space-y-2">
          {recent.map((operation) => (
            <Card
              key={operation.id}
              className="flex items-center gap-3 p-3.5"
              onClick={() => navigate({ name: "operation", id: operation.id })}
            >
              <span
                className={`grid h-9 w-9 place-items-center rounded-xl ${
                  operation.kind === "receipt"
                    ? "bg-[#FBE8EC] text-[#B95F76]"
                    : operation.kind === "sale"
                      ? "bg-[#FFF0DC] text-[#C07D38]"
                      : operation.kind === "pick"
                        ? "bg-[#E6F1ED] text-[#4E8C78]"
                        : "bg-[#E7EDF9] text-[#5778AD]"
                }`}
              >
                <Icon name={OPERATION_META[operation.kind].icon as IconName} size={17} />
              </span>
              <div className="min-w-0 flex-1">
                <p className="truncate text-[12px] font-semibold">
                  {operation.number} · {operation.partner || OPERATION_META[operation.kind].label}
                </p>
                <p className="mt-0.5 text-[10px] text-[#9B918B]">
                  {OPERATION_META[operation.kind].label} · {formatDate(operation.createdAt, true)}
                </p>
              </div>
              <Badge
                tone={
                  operation.status === "done"
                    ? "green"
                    : operation.status === "cancelled"
                      ? "neutral"
                      : operation.status === "ready"
                        ? "violet"
                        : "amber"
                }
              >
                {OPERATION_STATUS_META[operation.status].label}
              </Badge>
            </Card>
          ))}
        </div>
      )}

      <div className="mt-6 flex items-center justify-center gap-2 pb-2 text-[10px] text-[#AFA49E]">
        <Icon name="shield" size={13} /> База SQLite хранится только на этом устройстве
      </div>
    </div>
  );
}
