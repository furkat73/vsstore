import { useState } from "react";
import { useAppStore } from "../../state/AppStore";
import { Badge, Button, Card } from "../../ui/kit";
import { Icon } from "../../ui/Icon";
import { formatMoney, formatQty } from "../../domain/pricing";
import { completePick, updatePickProgress } from "../../services/inventory";
import { LinesProgress, OperationLineRow, Stepper, type OperationViewProps } from "./shared";

export default function PickView({ operation, reload, navigate }: OperationViewProps) {
  const { db, operations, refresh, toast } = useAppStore();
  const [busy, setBusy] = useState(false);
  const sale = operations.find((item) => item.id === operation.parentId);
  const pickedTotal = operation.lines.reduce((sum, line) => sum + line.pickedQty, 0);
  const done = operation.status === "ready" || operation.status === "done";

  async function step(lineId: string, delta: number) {
    if (!db) return;
    try {
      await updatePickProgress(db, operation.id, lineId, delta);
      await reload();
      await refresh();
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось обновить сборку");
    }
  }

  async function pickAll() {
    if (!db) return;
    setBusy(true);
    try {
      for (const line of operation.lines) {
        const remaining = line.qty - line.pickedQty;
        if (remaining > 0) {
          await updatePickProgress(db, operation.id, line.id, remaining);
        }
      }
      await reload();
      await refresh();
      toast("Все позиции отмечены собранными");
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось собрать всё");
    } finally {
      setBusy(false);
    }
  }

  async function finish() {
    if (!db) return;
    setBusy(true);
    try {
      await completePick(db, operation.id);
      await reload();
      await refresh();
      toast(`Сборка ${operation.number} завершена · можно отгружать`);
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось завершить сборку");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <Card className="p-4">
        <div className="flex items-center justify-between">
          <div>
            <p className="text-[9px] font-semibold tracking-[0.1em] text-[#A7837D] uppercase">
              Задача сборки
            </p>
            <p className="mt-1 text-[13px] font-semibold">{operation.partner}</p>
            {operation.note && (
              <p className="mt-0.5 text-[9.5px] text-[#9B918B]">{operation.note}</p>
            )}
          </div>
          <Badge tone={done ? "green" : "amber"}>
            {done ? "Собрано" : "В работе"}
          </Badge>
        </div>
        <LinesProgress current={pickedTotal} total={operation.totalQty} />
      </Card>

      <div className="mt-4 space-y-2.5">
        {operation.lines.map((line) => {
          const complete = line.pickedQty >= line.qty;
          return (
            <OperationLineRow
              key={line.id}
              name={line.productName}
              subtitle={`${line.barcode || "без ШК"} · ${formatMoney(line.salePrice)}`}
              qty={line.qty}
              price={line.salePrice}
              right={
                <>
                  <span className="flex items-center gap-1.5 text-[9.5px] text-[#9B918B]">
                    {complete && <Icon name="check" size={12} className="text-[#4E8C78]" />}
                    собрано {line.pickedQty} из {line.qty}
                  </span>
                  <Stepper
                    value={line.pickedQty}
                    onChange={(value) => step(line.id, value - line.pickedQty)}
                    max={line.qty}
                  />
                </>
              }
            />
          );
        })}
      </div>

      {!done && (
        <div className="mt-4 space-y-2">
          <Button full variant="outline" icon="check" onClick={pickAll} disabled={busy}>
            Отметить всё собранным
          </Button>
          <Button full icon="layers" onClick={finish} disabled={busy || pickedTotal < operation.totalQty}>
            {busy ? "Завершаем…" : "Завершить сборку"}
          </Button>
          {pickedTotal < operation.totalQty && (
            <p className="text-center text-[9px] text-[#AFA49E]">
              Соберите все позиции, чтобы передать продажу в отгрузку
            </p>
          )}
        </div>
      )}

      {done && sale && (
        <div className="mt-4 space-y-2">
          <div className="rounded-[18px] border border-[#DDEBE3] bg-[#F1F8F4] px-4 py-3.5">
            <p className="flex items-center gap-1.5 text-[11.5px] font-semibold text-[#4E8C78]">
              <Icon name="check" size={14} /> Сборка завершена
            </p>
            <p className="mt-1 text-[10px] leading-4 text-[#7E9A8D]">
              Продажа {sale.number} готова к отгрузке.
            </p>
          </div>
          <Button full icon="tag" onClick={() => navigate({ name: "operation", id: sale.id })}>
            К продаже {sale.number}
          </Button>
        </div>
      )}

      {sale && (
        <p className="mt-3 text-center text-[9px] text-[#AFA49E]">
          {formatQty(operation.totalQty)} шт. · заказ{" "}
          <button
            type="button"
            className="font-semibold text-[#A2596C]"
            onClick={() => navigate({ name: "operation", id: sale.id })}
          >
            {sale.number}
          </button>
        </p>
      )}
    </div>
  );
}
