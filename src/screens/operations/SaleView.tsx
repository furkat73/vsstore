import { useState } from "react";
import { useAppStore } from "../../state/AppStore";
import { Badge, Button, Card } from "../../ui/kit";
import { Icon } from "../../ui/Icon";
import { formatMoney, formatQty } from "../../domain/pricing";
import { cancelSale, createShipmentFromSale } from "../../services/inventory";
import { OperationLineRow, type OperationViewProps } from "./shared";

export default function SaleView({ operation, reload, navigate }: OperationViewProps) {
  const { db, operations, refresh, toast } = useAppStore();
  const [busy, setBusy] = useState(false);

  const pick = operations.find(
    (item) => item.kind === "pick" && item.parentId === operation.id && item.status !== "cancelled",
  );
  const shipment = operations.find(
    (item) =>
      item.kind === "shipment" && item.parentId === operation.id && item.status !== "cancelled",
  );

  const picked = pick ? pick.totalQty : 0;

  async function startShipment() {
    if (!db) return;
    setBusy(true);
    try {
      const created = await createShipmentFromSale(db, operation.id);
      await refresh();
      navigate({ name: "operation", id: created.id });
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось создать отгрузку");
    } finally {
      setBusy(false);
    }
  }

  async function cancel() {
    if (!db) return;
    setBusy(true);
    try {
      await cancelSale(db, operation.id);
      await refresh();
      await reload();
      toast("Продажа отменена, резерв снят");
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось отменить продажу");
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
              Покупатель
            </p>
            <p className="mt-1 text-[13px] font-semibold">{operation.partner}</p>
          </div>
          <div className="text-right">
            <p className="text-[9px] text-[#9B918B]">Сумма продажи</p>
            <p className="mt-0.5 text-[16px] font-semibold text-[#A2596C]">
              {formatMoney(operation.totalAmount)}
            </p>
          </div>
        </div>
        {operation.note && (
          <p className="mt-2 text-[10px] leading-4 text-[#9B918B]">{operation.note}</p>
        )}
        <div className="mt-3 flex gap-2 border-t border-[#F3EDE9] pt-3">
          <Badge tone="rose">{formatQty(operation.totalQty)} шт.</Badge>
          <Badge tone="neutral">резерв оформлен</Badge>
          {pick && (
            <Badge tone={pick.status === "done" || pick.status === "ready" ? "green" : "amber"}>
              сборка {pick.number}
            </Badge>
          )}
        </div>
      </Card>

      <div className="mt-4 space-y-2.5">
        {operation.lines.map((line) => (
          <OperationLineRow
            key={line.id}
            name={line.productName}
            subtitle={`${line.barcode || "без ШК"} · ${formatMoney(line.salePrice)} за шт.`}
            qty={line.qty}
            price={line.salePrice}
            right={
              <span className="text-[9.5px] text-[#9B918B]">
                себестоимость {formatMoney(line.unitCost * line.qty)}
              </span>
            }
          />
        ))}
      </div>

      <div className="mt-4 space-y-2">
        {pick && operation.status !== "done" && operation.status !== "cancelled" && (
          <Button
            full
            variant="outline"
            icon="layers"
            onClick={() => navigate({ name: "operation", id: pick.id })}
          >
            {pick.status === "ready" || pick.status === "done"
              ? `Сборка ${pick.number} завершена`
              : `Открыть сборку ${pick.number}`}
          </Button>
        )}

        {operation.status === "ready" &&
          (shipment ? (
            <Button
              full
              icon="truck"
              onClick={() => navigate({ name: "operation", id: shipment.id })}
            >
              Открыть отгрузку {shipment.number}
            </Button>
          ) : (
            <Button full icon="truck" onClick={startShipment} disabled={busy}>
              {busy ? "Создаём…" : "Создать отгрузку"}
            </Button>
          ))}

        {operation.status === "in_progress" && !pick && (
          <p className="rounded-[16px] border border-[#F0E2D6] bg-[#FFF8EF] px-3.5 py-3 text-[10px] leading-4 text-[#A07B4C]">
            Задача сборки не найдена — возможно, она была удалена вместе с документом.
          </p>
        )}

        {operation.status === "in_progress" && (
          <Button variant="outline" full icon="close" onClick={cancel} disabled={busy}>
            Отменить продажу и снять резерв
          </Button>
        )}

        {operation.status === "done" && (
          <div className="rounded-[18px] border border-[#DDEBE3] bg-[#F1F8F4] px-4 py-3.5">
            <p className="flex items-center gap-1.5 text-[11.5px] font-semibold text-[#4E8C78]">
              <Icon name="check" size={14} /> Продажа отгружена
            </p>
            <p className="mt-1 text-[10px] leading-4 text-[#7E9A8D]">
              Остаток списан, резерв снят. Проверьте движение в карточке товара.
            </p>
          </div>
        )}

        {operation.status === "cancelled" && (
          <div className="rounded-[18px] border border-[#EAE3DE] bg-[#F7F3F0] px-4 py-3.5">
            <p className="text-[11.5px] font-semibold text-[#8A7F78]">Продажа отменена</p>
            <p className="mt-1 text-[10px] leading-4 text-[#A79C95]">
              Зарезервированное количество возвращено в свободный остаток.
            </p>
          </div>
        )}
      </div>

      {shipment && operation.status !== "done" && (
        <Card
          className="mt-3 flex items-center gap-3 p-3.5"
          onClick={() => navigate({ name: "operation", id: shipment.id })}
        >
          <span className="grid h-9 w-9 place-items-center rounded-xl bg-[#E7EDF9] text-[#5778AD]">
            <Icon name="truck" size={17} />
          </span>
          <div className="flex-1">
            <p className="text-[11.5px] font-semibold">Отгрузка {shipment.number}</p>
            <p className="mt-0.5 text-[9.5px] text-[#9B918B]">Проверка сканером и списание</p>
          </div>
          <Icon name="arrow" size={16} className="text-[#B2A8A2]" />
        </Card>
      )}

      {pick && (
        <p className="mt-3 text-center text-[9px] text-[#AFA49E]">
          {formatQty(picked)} шт. к сборке · {pick.number}
        </p>
      )}
    </div>
  );
}
