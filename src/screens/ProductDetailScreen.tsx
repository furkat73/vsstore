import { useEffect, useState } from "react";
import { useAppStore } from "../state/AppStore";
import type { Navigate } from "../navigation";
import { Badge, Button, Card, ProgressBar, TopBar } from "../ui/kit";
import { Icon } from "../ui/Icon";
import { availableQty, formatMoney, formatQty, formatUsd, formatWeight, formatDate } from "../domain/pricing";
import { CATEGORY_META, OPERATION_META } from "../domain/types";
import { formatBarcode } from "../domain/barcode";
import type { ProductMovement } from "../db/repositories/operations";
import { listProductMovements } from "../db/repositories/operations";
import { createReceiptDraft, addProductToReceipt } from "../services/inventory";

export default function ProductDetailScreen({
  id,
  navigate,
  goBack,
}: {
  id: string;
  navigate: Navigate;
  goBack: () => void;
}) {
  const { products, db, refresh, toast } = useAppStore();
  const product = products.find((item) => item.id === id);
  const [movements, setMovements] = useState<ProductMovement[]>([]);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    let cancelled = false;
    if (!db) return;
    void listProductMovements(db, id).then((rows) => {
      if (!cancelled) setMovements(rows);
    });
    return () => {
      cancelled = true;
    };
  }, [db, id, products]);

  if (!product) {
    return (
      <div>
        <TopBar title="Товар не найден" onBack={goBack} />
        <Button full onClick={() => navigate({ name: "products" })}>
          В каталог
        </Button>
      </div>
    );
  }

  const free = availableQty(product.stockQty, product.reservedQty);
  const margin = product.salePrice - product.unitCost;
  const marginPercent = product.salePrice > 0 ? (margin / product.salePrice) * 100 : 0;
  const goodsCost = product.sourcePrice * product.fxRateToUzs;
  const logisticsCost = product.weightKg * product.logisticsRatePerKg;

  async function startReceipt() {
    if (!db || !product) return;
    setBusy(true);
    try {
      const receipt = await createReceiptDraft(db, "Прямой приход");
      await addProductToReceipt(db, receipt.id, product.id, 1);
      await refresh();
      navigate({ name: "operation", id: receipt.id });
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось создать приход");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <TopBar
        title={product.name}
        subtitle={CATEGORY_META[product.category].label}
        onBack={goBack}
        right={
          <Button
            size="sm"
            variant="outline"
            icon="edit"
            onClick={() => navigate({ name: "productForm", id: product.id })}
          >
            Изменить
          </Button>
        }
      />

      <Card className="p-4">
        <div className="flex items-start justify-between gap-3">
          <div className="min-w-0">
            <p className="text-[11px] leading-4 text-[#8F847E]">{product.description || "Без описания"}</p>
            <div className="mt-2 flex flex-wrap items-center gap-1.5">
              <Badge tone="violet">{product.sku}</Badge>
              <Badge tone="neutral">{formatWeight(product.weightKg)}</Badge>
            </div>
          </div>
          <div className="text-right">
            <p className="text-[19px] font-semibold tracking-[-0.02em]">
              {formatMoney(product.salePrice)}
            </p>
            <p className="mt-0.5 text-[10px] text-[#9B918B]">цена продажи</p>
          </div>
        </div>

        <div className="mt-4 grid grid-cols-3 gap-2 border-t border-[#F0EAE6] pt-3 text-center">
          <div>
            <p className="text-[15px] font-semibold">{formatQty(product.stockQty)}</p>
            <p className="text-[9px] text-[#9B918B]">на складе</p>
          </div>
          <div>
            <p className="text-[15px] font-semibold text-[#C07D38]">{formatQty(product.reservedQty)}</p>
            <p className="text-[9px] text-[#9B918B]">резерв</p>
          </div>
          <div>
            <p className="text-[15px] font-semibold text-[#4E8C78]">{formatQty(free)}</p>
            <p className="text-[9px] text-[#9B918B]">свободно</p>
          </div>
        </div>

        <div className="mt-4">
          <ProgressBar value={product.stockQty ? (free / product.stockQty) * 100 : 0} tone="green" />
        </div>
      </Card>

      <div className="mt-3 flex gap-2">
        <Button full variant="outline" icon="download" onClick={startReceipt} disabled={busy}>
          Приход
        </Button>
        <Button
          full
          icon="tag"
          onClick={() => navigate({ name: "saleForm", productId: product.id })}
          disabled={free <= 0}
        >
          Продать
        </Button>
      </div>

      <Card className="mt-3 overflow-hidden">
        <div className="border-b border-[#F0EAE6] px-4 py-3">
          <p className="text-[11px] font-semibold text-[#4A423E]">Расчёт цены</p>
        </div>
        <div className="divide-y divide-[#F5F0EC]">
          {[
            ["Цена закупки", formatUsd(product.sourcePrice)],
            ["Курс USD → UZS", formatMoney(product.fxRateToUzs)],
            ["Товар в сумах", formatMoney(goodsCost)],
            ["Вес единицы", formatWeight(product.weightKg)],
            ["Логистика за кг", formatMoney(product.logisticsRatePerKg)],
            ["Логистика на единицу", formatMoney(logisticsCost)],
            ["Прочие расходы", formatMoney(product.extraCostPerUnit)],
            ["Множитель наценки", `× ${product.markupMultiplier}`],
          ].map(([label, value]) => (
            <div key={label} className="flex items-center justify-between px-4 py-2.5">
              <span className="text-[11px] text-[#8F847E]">{label}</span>
              <span className="text-[11.5px] font-semibold">{value}</span>
            </div>
          ))}
        </div>
        <div className="bg-[#FBF7F4] px-4 py-3">
          <div className="flex items-center justify-between">
            <span className="text-[11px] font-semibold text-[#7C7069]">Себестоимость единицы</span>
            <span className="text-[13px] font-semibold">{formatMoney(product.unitCost)}</span>
          </div>
          <div className="mt-1.5 flex items-center justify-between">
            <span className="text-[11px] font-semibold text-[#7C7069]">Цена продажи</span>
            <span className="text-[15px] font-semibold text-[#A2596C]">
              {formatMoney(product.salePrice)}
            </span>
          </div>
          <div className="mt-1.5 flex items-center justify-between">
            <span className="text-[10px] text-[#9B918B]">Маржа</span>
            <span className="text-[10px] font-semibold text-[#4E8C78]">
              {formatMoney(margin)} · {Math.round(marginPercent)}%
            </span>
          </div>
        </div>
      </Card>

      <Card className="mt-3 overflow-hidden">
        <div className="flex items-center justify-between border-b border-[#F0EAE6] px-4 py-3">
          <p className="text-[11px] font-semibold text-[#4A423E]">Идентификация</p>
          <Icon name="barcode" size={16} className="text-[#A79C95]" />
        </div>
        <div className="flex items-center justify-between px-4 py-3">
          <span className="text-[11px] text-[#8F847E]">Штрихкод</span>
          <span className="font-mono text-[11.5px] font-semibold tracking-[0.06em]">
            {product.barcode ? formatBarcode(product.barcode) : "не привязан"}
          </span>
        </div>
        <div className="flex items-center justify-between border-t border-[#F5F0EC] px-4 py-3">
          <span className="text-[11px] text-[#8F847E]">Обновлён</span>
          <span className="text-[11px] font-medium">{formatDate(product.updatedAt, true)}</span>
        </div>
      </Card>

      <div className="mt-5">
        <p className="section-kicker">Движение</p>
        <h2 className="section-title mb-3">История товара</h2>
        {movements.length === 0 ? (
          <p className="rounded-[18px] border border-dashed border-[#DDD2CC] px-4 py-6 text-center text-[11px] text-[#9B918B]">
            Пока нет операций с этим товаром
          </p>
        ) : (
          <div className="space-y-2">
            {movements.map(({ operation, qty }) => (
              <Card
                key={`${operation.id}-${qty}`}
                className="flex items-center gap-3 p-3"
                onClick={() => navigate({ name: "operation", id: operation.id })}
              >
                <span className="grid h-8 w-8 place-items-center rounded-lg bg-[#F3EEEB] text-[#8A7F78]">
                  <Icon name={OPERATION_META[operation.kind].icon as "box"} size={15} />
                </span>
                <div className="min-w-0 flex-1">
                  <p className="truncate text-[11.5px] font-semibold">
                    {OPERATION_META[operation.kind].label} · {operation.number}
                  </p>
                  <p className="text-[10px] text-[#9B918B]">{formatDate(operation.createdAt, true)}</p>
                </div>
                <span className="text-[12px] font-semibold">
                  {operation.kind === "receipt" ? "+" : ""}
                  {formatQty(qty)} шт.
                </span>
              </Card>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}
