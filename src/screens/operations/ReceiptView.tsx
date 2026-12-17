import { useState } from "react";
import { useAppStore } from "../../state/AppStore";
import { Button, Card, EmptyState } from "../../ui/kit";
import { Icon } from "../../ui/Icon";
import { formatMoney, formatQty, weightedAverageCost } from "../../domain/pricing";
import ProductPicker from "../../components/ProductPicker";
import { addProductToReceipt, postReceipt, setReceiptLineQty } from "../../services/inventory";
import { OperationLineRow, Stepper, type OperationViewProps } from "./shared";

export default function ReceiptView({
  operation,
  reload,
  navigate,
  onScan,
}: OperationViewProps) {
  const { db, settings, products, refresh, toast } = useAppStore();
  const [busy, setBusy] = useState(false);
  const [pickerOpen, setPickerOpen] = useState(false);
  const done = operation.status === "done";

  async function changeQty(lineId: string, qty: number) {
    if (!db) return;
    try {
      await setReceiptLineQty(db, operation.id, lineId, qty);
      await reload();
      await refresh();
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось изменить количество");
    }
  }

  async function addProduct(productId: string) {
    if (!db) return;
    setPickerOpen(false);
    try {
      await addProductToReceipt(db, operation.id, productId, 1);
      await reload();
      await refresh();
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось добавить товар");
    }
  }

  async function post() {
    if (!db) return;
    setBusy(true);
    try {
      await postReceipt(db, operation.id, settings);
      await refresh();
      await reload();
      toast(`Приход ${operation.number} проведён · остатки обновлены`);
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось провести приход");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <div className="flex gap-2">
        <Button full icon="scan" variant="outline" onClick={onScan} disabled={done}>
          Сканировать
        </Button>
        <Button full icon="plus" variant="soft" onClick={() => setPickerOpen(true)} disabled={done}>
          Из каталога
        </Button>
      </div>

      {operation.orderId && (
        <Card
          className="mt-3 flex items-center gap-3 p-3.5"
          onClick={() => navigate({ name: "order", id: operation.orderId! })}
        >
          <span className="grid h-9 w-9 place-items-center rounded-xl bg-[#EEE7FA] text-[#7D62AE]">
            <Icon name="cart" size={17} />
          </span>
          <div className="flex-1">
            <p className="text-[11.5px] font-semibold">Приход по заказу</p>
            <p className="mt-0.5 text-[9.5px] text-[#9B918B]">Открыть заказ поставщика</p>
          </div>
          <Icon name="arrow" size={16} className="text-[#B2A8A2]" />
        </Card>
      )}

      <div className="mt-4 space-y-2.5">
        {operation.lines.length === 0 && (
          <EmptyState
            icon="download"
            title="В приходе нет товаров"
            text="Отсканируйте штрихкод или выберите товары из каталога, чтобы принять их на склад."
          />
        )}

        {operation.lines.map((line) => {
          const product = products.find((item) => item.id === line.productId);
          const projected = product
            ? weightedAverageCost(product.stockQty, product.unitCost, line.qty, line.unitCost)
            : line.unitCost;
          return (
            <OperationLineRow
              key={line.id}
              name={line.productName}
              subtitle={`${line.barcode || "без ШК"} · себестоимость ${formatMoney(line.unitCost)}`}
              qty={line.qty}
              price={line.unitCost}
              right={
                done ? (
                  <span className="text-[10px] text-[#9B918B]">
                    принято · остаток {formatQty(product?.stockQty ?? 0)} шт.
                  </span>
                ) : (
                  <>
                    <span className="text-[9.5px] text-[#9B918B]">
                      средняя после приёма {formatMoney(projected)}
                    </span>
                    <div className="flex items-center gap-2.5">
                      <Stepper
                        value={line.qty}
                        onChange={(value) => changeQty(line.id, value)}
                        min={0}
                      />
                      <button
                        type="button"
                        onClick={() => changeQty(line.id, 0)}
                        aria-label="Удалить позицию"
                        className="grid h-7 w-7 place-items-center rounded-full bg-[#FBF0F2] text-[#B95F76]"
                      >
                        <Icon name="trash" size={13} />
                      </button>
                    </div>
                  </>
                )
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
            <div className="mt-2 flex items-center justify-between border-t border-[#F3EDE9] pt-2">
              <span className="text-[11.5px] font-semibold text-[#7C7069]">Сумма прихода</span>
              <span className="text-[16px] font-semibold text-[#A2596C]">
                {formatMoney(operation.totalAmount)}
              </span>
            </div>
          </Card>

          <Button full className="mt-3" icon="check" onClick={post} disabled={busy || !operation.lines.length}>
            {busy ? "Проводим…" : "Провести приход"}
          </Button>
          <p className="mt-2 text-center text-[9px] leading-4 text-[#AFA49E]">
            Средневзвешенная себестоимость и цена продажи пересчитаются автоматически
          </p>
        </>
      )}

      {done && (
        <div className="mt-4 rounded-[18px] border border-[#DDEBE3] bg-[#F1F8F4] px-4 py-3.5">
          <p className="flex items-center gap-1.5 text-[11.5px] font-semibold text-[#4E8C78]">
            <Icon name="check" size={14} /> Приход проведён
          </p>
          <p className="mt-1 text-[10px] leading-4 text-[#7E9A8D]">
            Остатки увеличены, себестоимость пересчитана по средней. Операция сохранена в SQLite.
          </p>
          <Button
            size="sm"
            variant="outline"
            className="mt-3"
            onClick={() => navigate({ name: "products" })}
          >
            Проверить остатки
          </Button>
        </div>
      )}

      <ProductPicker
        open={pickerOpen}
        title="Добавить товар в приход"
        onClose={() => setPickerOpen(false)}
        onPick={(product) => addProduct(product.id)}
      />
    </div>
  );
}
