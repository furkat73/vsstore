import { useState } from "react";
import { useAppStore } from "../../state/AppStore";
import { Badge, Button, Card, TextInput } from "../../ui/kit";
import { Icon } from "../../ui/Icon";
import { formatMoney, formatQty } from "../../domain/pricing";
import { postShipment, setShipmentLinePicked, verifyShipmentScan } from "../../services/inventory";
import { LinesProgress, OperationLineRow, Stepper, type OperationViewProps } from "./shared";

export default function ShipmentView({ operation, reload, navigate, onScan }: OperationViewProps) {
  const { db, operations, refresh, toast } = useAppStore();
  const [busy, setBusy] = useState(false);
  const [code, setCode] = useState("");
  const sale = operations.find((item) => item.id === operation.parentId);
  const verified = operation.lines.reduce((sum, line) => sum + line.pickedQty, 0);
  const allVerified = operation.lines.every((line) => line.pickedQty >= line.qty);
  const done = operation.status === "done";

  async function scanCode(rawCode: string) {
    if (!db || !rawCode.trim()) return;
    try {
      await verifyShipmentScan(db, operation.id, rawCode);
      await reload();
      await refresh();
      setCode("");
      toast(`Позиция подтверждена: ${rawCode}`);
    } catch (error) {
      toast(error instanceof Error ? error.message : "Штрихкод не найден в отгрузке");
    }
  }

  async function setPicked(lineId: string, value: number) {
    if (!db) return;
    try {
      await setShipmentLinePicked(db, lineId, value);
      await reload();
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось изменить количество");
    }
  }

  async function post() {
    if (!db) return;
    setBusy(true);
    try {
      await postShipment(db, operation.id);
      await refresh();
      await reload();
      toast(`Отгрузка ${operation.number} проведена · остатки списаны`);
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось провести отгрузку");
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
              Получатель
            </p>
            <p className="mt-1 text-[13px] font-semibold">{operation.partner}</p>
            {sale && <p className="mt-0.5 text-[9.5px] text-[#9B918B]">Продажа {sale.number}</p>}
          </div>
          <Badge tone={done ? "green" : "blue"}>
            {done ? "Отгружено" : "Проверка"}
          </Badge>
        </div>
        <LinesProgress current={verified} total={operation.totalQty} />
      </Card>

      {!done && (
        <>
          <div className="mt-3 flex gap-2">
            <Button full icon="scan" onClick={onScan}>
              Сканировать
            </Button>
            <Button
              full
              variant="outline"
              icon="check"
              onClick={() => {
                operation.lines.forEach((line) => void setPicked(line.id, line.qty));
              }}
            >
              Проверить всё
            </Button>
          </div>

          <div className="mt-3 flex gap-2">
            <TextInput
              value={code}
              onChange={(event) => setCode(event.target.value)}
              onKeyDown={(event) => {
                if (event.key === "Enter") void scanCode(code);
              }}
              placeholder="Ручной ввод штрихкода"
              inputMode="numeric"
            />
            <Button variant="dark" onClick={() => scanCode(code)} disabled={!code.trim()}>
              Проверить
            </Button>
          </div>
        </>
      )}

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
                    проверено {line.pickedQty} из {line.qty}
                  </span>
                  {!done && (
                    <Stepper
                      value={line.pickedQty}
                      onChange={(value) => setPicked(line.id, value)}
                      max={line.qty}
                    />
                  )}
                </>
              }
            />
          );
        })}
      </div>

      {!done && (
        <>
          <Card className="mt-4 p-4">
            <div className="flex items-center justify-between text-[11px]">
              <span className="text-[#8C817B]">Позиций</span>
              <span className="font-semibold">{operation.lines.length}</span>
            </div>
            <div className="mt-1.5 flex items-center justify-between text-[11px]">
              <span className="text-[#8C817B]">Количество</span>
              <span className="font-semibold">{formatQty(operation.totalQty)} шт.</span>
            </div>
          </Card>

          <Button
            full
            className="mt-3"
            icon="truck"
            onClick={post}
            disabled={busy || !allVerified}
          >
            {busy ? "Отгружаем…" : "Провести отгрузку"}
          </Button>
          {!allVerified && (
            <p className="mt-2 text-center text-[9px] leading-4 text-[#AFA49E]">
              Подтвердите каждую позицию сканером или вручную — списание защищено от ошибок
            </p>
          )}
        </>
      )}

      {done && (
        <div className="mt-4 rounded-[18px] border border-[#DDEBE3] bg-[#F1F8F4] px-4 py-3.5">
          <p className="flex items-center gap-1.5 text-[11.5px] font-semibold text-[#4E8C78]">
            <Icon name="check" size={14} /> Отгрузка проведена
          </p>
          <p className="mt-1 text-[10px] leading-4 text-[#7E9A8D]">
            Остаток и резерв списаны, продажа закрыта.
          </p>
          <Button
            size="sm"
            variant="outline"
            className="mt-3"
            onClick={() => navigate({ name: "operations", kind: "shipment" })}
          >
            Все отгрузки
          </Button>
        </div>
      )}
    </div>
  );
}
