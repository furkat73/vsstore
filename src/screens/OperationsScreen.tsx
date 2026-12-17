import { useState } from "react";
import { useAppStore } from "../state/AppStore";
import type { Navigate } from "../navigation";
import type { OperationKind } from "../domain/types";
import { OPERATION_META, OPERATION_STATUS_META, ORDER_STATUS_META } from "../domain/types";
import { Badge, Button, Card, EmptyState, Segmented } from "../ui/kit";
import { Icon, type IconName } from "../ui/Icon";
import { formatDate, formatMoney, formatQty } from "../domain/pricing";
import { createReceiptDraft } from "../services/inventory";

type Tab = "order" | OperationKind;

const TABS: { value: Tab; label: string }[] = [
  { value: "order", label: "Заказ" },
  { value: "receipt", label: "Приход" },
  { value: "sale", label: "Продажа" },
  { value: "pick", label: "Сборка" },
  { value: "shipment", label: "Отгрузка" },
];

const ACCENTS: Record<OperationKind, string> = {
  receipt: "bg-[#FBE8EC] text-[#B95F76]",
  sale: "bg-[#FFF0DC] text-[#C07D38]",
  pick: "bg-[#E6F1ED] text-[#4E8C78]",
  shipment: "bg-[#E7EDF9] text-[#5778AD]",
};

const TONE_BY_STATUS: Record<string, "green" | "amber" | "violet" | "neutral" | "rose"> = {
  draft: "neutral",
  sent: "violet",
  confirmed: "amber",
  received: "green",
  in_progress: "amber",
  ready: "violet",
  done: "green",
  cancelled: "neutral",
};

export default function OperationsScreen({
  kind,
  navigate,
}: {
  kind?: OperationKind;
  navigate: Navigate;
}) {
  const { orders, operations, operationCounts, orderCounts, db, refresh, toast } = useAppStore();
  const [tab, setTab] = useState<Tab>(kind ?? "order");
  const [busy, setBusy] = useState(false);

  const counts: Record<Tab, number> = {
    order: orderCounts.draft + orderCounts.sent + orderCounts.confirmed,
    receipt: operationCounts.receipt.open,
    sale: operationCounts.sale.open,
    pick: operationCounts.pick.open,
    shipment: operationCounts.shipment.open,
  };

  async function startDirectReceipt() {
    if (!db) return;
    setBusy(true);
    try {
      const receipt = await createReceiptDraft(db, "Прямой приход");
      await refresh();
      navigate({ name: "operation", id: receipt.id });
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось создать приход");
    } finally {
      setBusy(false);
    }
  }

  const list = tab === "order" ? [] : operations.filter((operation) => operation.kind === tab);

  return (
    <div>
      <div className="mb-4 flex items-end justify-between">
        <div>
          <p className="section-kicker">Документы</p>
          <h1 className="section-title text-[22px]">Операции</h1>
        </div>
        <Button size="sm" variant="soft" icon="scan" onClick={() => navigate({ name: "home" })}>
          Сканер
        </Button>
      </div>

      <Segmented
        value={tab}
        onChange={setTab}
        options={TABS.map((item) => ({ ...item, count: counts[item.value] }))}
      />

      <div className="mt-4">
        {tab === "order" && (
          <>
            <Button
              full
              icon="plus"
              onClick={() => navigate({ name: "orderForm" })}
              className="mb-3"
            >
              Новый заказ поставщику
            </Button>

            {orders.length === 0 ? (
              <EmptyState
                icon="cart"
                title="Заказов пока нет"
                text="Создайте заказ, подтвердите его и переведите в приход одной кнопкой."
              />
            ) : (
              <div className="space-y-2.5">
                {orders.map((order) => (
                  <Card
                    key={order.id}
                    className="p-4"
                    onClick={() => navigate({ name: "order", id: order.id })}
                  >
                    <div className="flex items-start justify-between gap-2">
                      <div>
                        <p className="text-[13.5px] font-semibold">{order.number}</p>
                        <p className="mt-0.5 text-[10px] text-[#9B918B]">
                          {order.supplier || "Поставщик не указан"}
                        </p>
                      </div>
                      <Badge tone={TONE_BY_STATUS[order.status] ?? "neutral"}>
                        {ORDER_STATUS_META[order.status].label}
                      </Badge>
                    </div>
                    <div className="mt-3 flex items-center justify-between border-t border-[#F3EDE9] pt-2.5">
                      <span className="text-[10px] text-[#9B918B]">
                        {formatQty(order.totalQty)} шт. · {formatDate(order.createdAt)}
                      </span>
                      <span className="text-[12px] font-semibold">{formatMoney(order.totalCost)}</span>
                    </div>
                  </Card>
                ))}
              </div>
            )}
          </>
        )}

        {tab === "receipt" && (
          <>
            <Button full icon="plus" onClick={startDirectReceipt} disabled={busy} className="mb-3">
              {busy ? "Создаём…" : "Прямой приход без заказа"}
            </Button>
            {list.length === 0 ? (
              <EmptyState
                icon="download"
                title="Нет приходов"
                text="Приход создаётся из подтверждённого заказа или напрямую — со сканированием штрихкодов."
              />
            ) : (
              <div className="space-y-2.5">
                {list.map((operation) => (
                  <OperationCard
                    key={operation.id}
                    operation={operation}
                    onClick={() => navigate({ name: "operation", id: operation.id })}
                  />
                ))}
              </div>
            )}
          </>
        )}

        {tab === "sale" && (
          <>
            <Button
              full
              icon="plus"
              onClick={() => navigate({ name: "saleForm" })}
              className="mb-3"
            >
              Новая продажа
            </Button>
            {list.length === 0 ? (
              <EmptyState
                icon="tag"
                title="Продаж пока нет"
                text="Продажа резервирует остаток и создаёт задачу на сборку."
              />
            ) : (
              <div className="space-y-2.5">
                {list.map((operation) => (
                  <OperationCard
                    key={operation.id}
                    operation={operation}
                    onClick={() => navigate({ name: "operation", id: operation.id })}
                  />
                ))}
              </div>
            )}
          </>
        )}

        {(tab === "pick" || tab === "shipment") && (
          <>
            <div className="mb-3 flex items-center gap-2 rounded-[16px] border border-[#EFE7E2] bg-[#FBF7F4] px-3.5 py-3">
              <Icon name={tab === "pick" ? "layers" : "truck"} size={16} className="text-[#A2596C]" />
              <p className="text-[10px] leading-4 text-[#8C817B]">
                {tab === "pick"
                  ? "Задачи сборки создаются автоматически при продаже."
                  : "Отгрузка доступна после завершения сборки — с проверкой сканером."}
              </p>
            </div>
            {list.length === 0 ? (
              <EmptyState
                icon={tab === "pick" ? "layers" : "truck"}
                title={tab === "pick" ? "Нечего собирать" : "Нет отгрузок"}
                text={
                  tab === "pick"
                    ? "Создайте продажу — задача на сборку появится здесь."
                    : "Начните отгрузку из готовой продажи."
                }
              />
            ) : (
              <div className="space-y-2.5">
                {list.map((operation) => (
                  <OperationCard
                    key={operation.id}
                    operation={operation}
                    onClick={() => navigate({ name: "operation", id: operation.id })}
                  />
                ))}
              </div>
            )}
          </>
        )}
      </div>
    </div>
  );
}

function OperationCard({
  operation,
  onClick,
}: {
  operation: {
    id: string;
    number: string;
    kind: OperationKind;
    status: keyof typeof OPERATION_STATUS_META;
    partner: string;
    totalQty: number;
    totalAmount: number;
    createdAt: string;
  };
  onClick: () => void;
}) {
  return (
    <Card className="flex items-center gap-3 p-3.5" onClick={onClick}>
      <span className={`grid h-10 w-10 place-items-center rounded-xl ${ACCENTS[operation.kind]}`}>
        <Icon name={OPERATION_META[operation.kind].icon as IconName} size={18} />
      </span>
      <div className="min-w-0 flex-1">
        <p className="truncate text-[12.5px] font-semibold">{operation.number}</p>
        <p className="mt-0.5 truncate text-[10px] text-[#9B918B]">
          {operation.partner || OPERATION_META[operation.kind].label} ·{" "}
          {formatDate(operation.createdAt)}
        </p>
        <p className="mt-1 text-[10px] font-medium text-[#7C7069]">
          {formatQty(operation.totalQty)} шт. · {formatMoney(operation.totalAmount)}
        </p>
      </div>
      <Badge tone={TONE_BY_STATUS[operation.status] ?? "neutral"}>
        {OPERATION_STATUS_META[operation.status].label}
      </Badge>
    </Card>
  );
}
