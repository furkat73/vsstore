import { useEffect, useState } from "react";
import { useAppStore } from "../state/AppStore";
import type { Navigate } from "../navigation";
import { Badge, Button, Card, ProgressBar, TopBar } from "../ui/kit";
import { Icon } from "../ui/Icon";
import { CATEGORY_META, ORDER_STATUS_META, type OrderLine, type OrderStatus } from "../domain/types";
import { formatDate, formatMoney, formatQty, formatUsd } from "../domain/pricing";
import { listOrderLines } from "../db/repositories/orders";
import { changeOrderStatus, createReceiptFromOrder } from "../services/inventory";

const STEPS: { status: OrderStatus; label: string }[] = [
  { status: "draft", label: "Черновик" },
  { status: "sent", label: "Отправлен" },
  { status: "confirmed", label: "Подтверждён" },
  { status: "received", label: "Принят" },
];

export default function OrderDetailScreen({
  id,
  navigate,
  goBack,
}: {
  id: string;
  navigate: Navigate;
  goBack: () => void;
}) {
  const { orders, db, refresh, toast } = useAppStore();
  const order = orders.find((item) => item.id === id);
  const [lines, setLines] = useState<OrderLine[]>([]);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    let cancelled = false;
    if (!db) return;
    void listOrderLines(db, id).then((rows) => {
      if (!cancelled) setLines(rows);
    });
    return () => {
      cancelled = true;
    };
  }, [db, id, order?.status]);

  if (!order) {
    return (
      <div>
        <TopBar title="Заказ не найден" onBack={goBack} />
        <Button full onClick={() => navigate({ name: "operations", kind: "receipt" })}>
          К операциям
        </Button>
      </div>
    );
  }

  const receivedQty = lines.reduce((sum, line) => sum + line.receivedQty, 0);
  const orderedQty = lines.reduce((sum, line) => sum + line.orderedQty, 0);
  const progress = orderedQty ? (receivedQty / orderedQty) * 100 : 0;

  async function run(action: () => Promise<void>, success: string) {
    setBusy(true);
    try {
      await action();
      await refresh();
      toast(success);
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось выполнить действие");
    } finally {
      setBusy(false);
    }
  }

  async function toReceipt() {
    if (!db) return;
    setBusy(true);
    try {
      const receipt = await createReceiptFromOrder(db, order!.id);
      await refresh();
      navigate({ name: "operation", id: receipt.id });
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось создать приход");
    } finally {
      setBusy(false);
    }
  }

  const stepIndex = STEPS.findIndex((step) => step.status === order.status);

  return (
    <div>
      <TopBar
        title={`Заказ ${order.number}`}
        subtitle="Поставка"
        onBack={goBack}
        right={
          order.status === "draft" ? (
            <Button
              size="sm"
              variant="outline"
              icon="edit"
              onClick={() => navigate({ name: "orderForm", id: order.id })}
            >
              Изменить
            </Button>
          ) : undefined
        }
      />

      <Card className="p-4">
        <div className="flex items-start justify-between gap-2">
          <div className="min-w-0">
            <p className="text-[12.5px] font-semibold">{order.supplier || "Поставщик не указан"}</p>
            <p className="mt-1 text-[10px] leading-4 text-[#9B918B]">
              {order.note || "Без комментария"}
            </p>
          </div>
          <Badge tone={order.status === "received" ? "green" : order.status === "confirmed" ? "amber" : "violet"}>
            {ORDER_STATUS_META[order.status].label}
          </Badge>
        </div>

        <div className="mt-4 flex items-center justify-between">
          {STEPS.map((step, index) => {
            const done = index <= stepIndex;
            return (
              <div key={step.status} className="flex flex-1 flex-col items-center">
                <span
                  className={`grid h-6 w-6 place-items-center rounded-full text-[9px] font-bold ${
                    done ? "bg-[#A95E72] text-white" : "bg-[#F1ECE8] text-[#B0A59F]"
                  }`}
                >
                  {index < stepIndex ? <Icon name="check" size={11} strokeWidth={3} /> : index + 1}
                </span>
                <span
                  className={`mt-1 text-center text-[8px] font-semibold ${
                    done ? "text-[#7C7069]" : "text-[#B6ACA6]"
                  }`}
                >
                  {step.label}
                </span>
              </div>
            );
          })}
        </div>

        {order.status !== "received" && (
          <div className="mt-3">
            <ProgressBar value={progress} tone="rose" />
            <p className="mt-1.5 text-[9.5px] text-[#9B918B]">
              Принято {formatQty(receivedQty)} из {formatQty(orderedQty)} шт.
            </p>
          </div>
        )}

        <div className="mt-3 grid grid-cols-2 gap-2 border-t border-[#F3EDE9] pt-3">
          <div>
            <p className="text-[9px] text-[#9B918B]">Создан</p>
            <p className="mt-0.5 text-[10.5px] font-medium">{formatDate(order.createdAt, true)}</p>
          </div>
          <div>
            <p className="text-[9px] text-[#9B918B]">Курс / наценка</p>
            <p className="mt-0.5 text-[10.5px] font-medium">
              {formatMoney(order.fxRateToUzs)} · ×{order.markupMultiplier}
            </p>
          </div>
        </div>
      </Card>

      <div className="mt-5">
        <p className="section-kicker">Состав</p>
        <h2 className="section-title mb-3">Позиции · {lines.length}</h2>
        <div className="space-y-2">
          {lines.map((line) => (
            <Card key={line.id} className="p-3.5">
              <div className="flex items-start justify-between gap-2">
                <div className="min-w-0">
                  <p className="truncate text-[12px] font-semibold">{line.productName}</p>
                  <p className="mt-0.5 text-[9.5px] text-[#9B918B]">
                    {CATEGORY_META[line.category].short} · {formatUsd(line.sourcePrice)} · {line.weightKg} кг
                  </p>
                </div>
                <div className="text-right">
                  <p className="text-[11.5px] font-semibold">{formatQty(line.orderedQty)} шт.</p>
                  <p className="text-[9.5px] text-[#9B918B]">
                    принято {formatQty(line.receivedQty)}
                  </p>
                </div>
              </div>
              <div className="mt-2 flex items-center justify-between border-t border-[#F3EDE9] pt-2 text-[10px]">
                <span className="text-[#8C817B]">
                  себестоимость {formatMoney(line.unitCost)} · продажа{" "}
                  {formatMoney(line.salePrice)}
                </span>
                <span className="font-semibold">{formatMoney(line.lineCostTotal)}</span>
              </div>
            </Card>
          ))}
        </div>
      </div>

      <Card className="mt-4 p-4">
        <div className="flex items-center justify-between text-[11px]">
          <span className="text-[#8C817B]">Количество</span>
          <span className="font-semibold">{formatQty(order.totalQty)} шт.</span>
        </div>
        <div className="mt-2 flex items-center justify-between border-t border-[#F3EDE9] pt-2">
          <span className="text-[11.5px] font-semibold text-[#7C7069]">Сумма закупки</span>
          <span className="text-[17px] font-semibold text-[#A2596C]">{formatMoney(order.totalCost)}</span>
        </div>
      </Card>

      <div className="mt-4 space-y-2 pb-2">
        {order.status === "draft" && (
          <Button
            full
            icon="cart"
            disabled={busy}
            onClick={() =>
              run(() => changeOrderStatus(db!, order.id, "sent"), "Заказ отправлен поставщику")
            }
          >
            Отправить поставщику
          </Button>
        )}
        {order.status === "sent" && (
          <Button
            full
            icon="check"
            disabled={busy}
            onClick={() =>
              run(
                () => changeOrderStatus(db!, order.id, "confirmed"),
                "Заказ подтверждён — можно принимать товар",
              )
            }
          >
            Подтвердить заказ
          </Button>
        )}
        {order.status === "confirmed" && (
          <Button full icon="download" disabled={busy} onClick={toReceipt}>
            Передать в приход
          </Button>
        )}
        {order.status === "received" && (
          <div className="rounded-[16px] border border-[#DDEBE3] bg-[#F1F8F4] px-4 py-3 text-center">
            <p className="text-[11px] font-semibold text-[#4E8C78]">Заказ полностью принят</p>
            <p className="mt-0.5 text-[9.5px] text-[#7E9A8D]">
              Остатки и себестоимость обновлены при проведении прихода
            </p>
          </div>
        )}
        <Button
          full
          variant="outline"
          icon="layers"
          onClick={() => navigate({ name: "operations", kind: "receipt" })}
        >
          Все приходы
        </Button>
      </div>
    </div>
  );
}
