import { useEffect, useMemo, useState } from "react";
import { useAppStore } from "../state/AppStore";
import type { Navigate } from "../navigation";
import { Badge, Button, Card, Chip, Field, NumberInput, Sheet, TextInput, TopBar } from "../ui/kit";
import { Icon } from "../ui/Icon";
import ProductPicker from "../components/ProductPicker";
import { CATEGORY_IDS, CATEGORY_META, type Category, type Product } from "../domain/types";
import { formatMoney, formatWeight } from "../domain/pricing";
import { buildOrderLine, createOrder, updateDraftOrder, type OrderLineInput } from "../services/inventory";
import { listOrderLines } from "../db/repositories/orders";

export default function OrderFormScreen({
  id,
  replace,
  goBack,
}: {
  id?: string;
  replace: Navigate;
  goBack: () => void;
}) {
  const { db, settings, orders, refresh, toast } = useAppStore();
  const existing = id ? orders.find((order) => order.id === id) : undefined;

  const [supplier, setSupplier] = useState(existing?.supplier ?? "VS Distribution · Miami");
  const [note, setNote] = useState(existing?.note ?? "");
  const [lines, setLines] = useState<OrderLineInput[]>([]);
  const [pickerOpen, setPickerOpen] = useState(false);
  const [customOpen, setCustomOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [loaded, setLoaded] = useState(!id);

  const [customName, setCustomName] = useState("");
  const [customCategory, setCustomCategory] = useState<Category>("perfume");
  const [customBarcode, setCustomBarcode] = useState("");
  const [customPrice, setCustomPrice] = useState(0);
  const [customWeight, setCustomWeight] = useState(0.3);
  const [customQty, setCustomQty] = useState(1);

  useEffect(() => {
    let cancelled = false;
    if (!id || !db) return;
    void listOrderLines(db, id).then((rows) => {
      if (cancelled) return;
      setLines(
        rows.map((line) => ({
          productId: line.productId,
          productName: line.productName,
          category: line.category,
          barcode: line.barcode,
          sku: line.sku,
          orderedQty: line.orderedQty,
          sourcePrice: line.sourcePrice,
          weightKg: line.weightKg,
        })),
      );
      setLoaded(true);
    });
    return () => {
      cancelled = true;
    };
  }, [db, id]);

  const preview = useMemo(
    () => lines.map((line) => buildOrderLine(settings, "preview", line)),
    [lines, settings],
  );

  const totalQty = preview.reduce((sum, line) => sum + line.orderedQty, 0);
  const totalCost = preview.reduce((sum, line) => sum + line.lineCostTotal, 0);

  function addProduct(product: Product) {
    setPickerOpen(false);
    setLines((current) => {
      const index = current.findIndex((line) => line.productId === product.id);
      if (index >= 0) {
        const next = [...current];
        next[index] = { ...next[index], orderedQty: next[index].orderedQty + 1 };
        return next;
      }
      return [
        ...current,
        {
          productId: product.id,
          productName: product.name,
          category: product.category,
          barcode: product.barcode,
          sku: product.sku,
          orderedQty: 1,
          sourcePrice: product.sourcePrice,
          weightKg: product.weightKg,
        },
      ];
    });
  }

  function addCustomLine() {
    if (!customName.trim()) {
      toast("Укажите название новой позиции");
      return;
    }
    setLines((current) => [
      ...current,
      {
        productId: null,
        productName: customName,
        category: customCategory,
        barcode: customBarcode,
        sku: "",
        orderedQty: Math.max(1, customQty),
        sourcePrice: customPrice,
        weightKg: customWeight,
      },
    ]);
    setCustomOpen(false);
    setCustomName("");
    setCustomBarcode("");
    setCustomPrice(0);
    setCustomQty(1);
  }

  function updateLine(index: number, patch: Partial<OrderLineInput>) {
    setLines((current) =>
      current.map((line, position) => (position === index ? { ...line, ...patch } : line)),
    );
  }

  function removeLine(index: number) {
    setLines((current) => current.filter((_, position) => position !== index));
  }

  async function save() {
    if (!db) return;
    if (lines.length === 0) {
      toast("Добавьте хотя бы одну позицию");
      return;
    }
    if (lines.some((line) => !line.productName.trim() || line.orderedQty <= 0)) {
      toast("Проверьте наименования и количество");
      return;
    }
    setBusy(true);
    try {
      const payload = { supplier, note, lines };
      const saved = existing
        ? await updateDraftOrder(db, settings, existing.id, payload)
        : await createOrder(db, settings, payload);
      await refresh();
      toast(existing ? "Заказ обновлён" : `Заказ ${saved.number} создан`);
      replace({ name: "order", id: saved.id });
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось сохранить заказ");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <TopBar
        title={existing ? `Заказ ${existing.number}` : "Новый заказ"}
        subtitle="Закупка у поставщика"
        onBack={goBack}
      />

      <Card className="space-y-3.5 p-4">
        <Field label="Поставщик">
          <TextInput
            value={supplier}
            onChange={(event) => setSupplier(event.target.value)}
            placeholder="VS Distribution · Miami"
          />
        </Field>
        <Field label="Комментарий" hint="Например: плановое пополнение на сезон">
          <TextInput value={note} onChange={(event) => setNote(event.target.value)} />
        </Field>
        <div className="flex items-center gap-2 rounded-[12px] bg-[#FBF7F4] px-3 py-2.5">
          <Icon name="wallet" size={15} className="text-[#A2596C]" />
          <p className="text-[10px] leading-4 text-[#8C817B]">
            Курс {formatMoney(settings.fxRateToUzs)} · логистика{" "}
            {formatMoney(settings.logisticsRatePerKg)}/кг · наценка ×{settings.markupMultiplier}
          </p>
        </div>
      </Card>

      <div className="mt-5 flex items-end justify-between">
        <div>
          <p className="section-kicker">Позиции</p>
          <h2 className="section-title">Состав заказа</h2>
        </div>
        <div className="flex gap-1.5">
          <Button size="sm" variant="outline" icon="plus" onClick={() => setCustomOpen(true)}>
            Своя
          </Button>
          <Button size="sm" variant="soft" icon="box" onClick={() => setPickerOpen(true)}>
            Каталог
          </Button>
        </div>
      </div>

      <div className="mt-3 space-y-2.5">
        {!loaded && (
          <p className="rounded-[18px] border border-dashed border-[#DDD2CC] px-4 py-6 text-center text-[11px] text-[#9B918B]">
            Загружаем позиции заказа…
          </p>
        )}

        {loaded && lines.length === 0 && (
          <div className="rounded-[20px] border border-dashed border-[#DDD2CC] px-5 py-8 text-center">
            <p className="text-[12px] font-semibold text-[#4A423E]">Пока нет позиций</p>
            <p className="mt-1 text-[10px] leading-4 text-[#9B918B]">
              Выберите товары из каталога или добавьте новую позицию вручную.
            </p>
          </div>
        )}

        {lines.map((line, index) => {
          const computed = preview[index];
          return (
            <Card key={`${line.productName}-${index}`} className="p-3.5">
              <div className="flex items-start gap-2">
                <div className="min-w-0 flex-1">
                  <p className="truncate text-[12.5px] font-semibold">{line.productName}</p>
                  <p className="mt-0.5 text-[9.5px] text-[#9B918B]">
                    {CATEGORY_META[line.category].label}
                    {line.barcode ? ` · ${line.barcode}` : ""}
                  </p>
                </div>
                <button
                  type="button"
                  onClick={() => removeLine(index)}
                  aria-label="Удалить позицию"
                  className="grid h-7 w-7 place-items-center rounded-full bg-[#F5EFEC] text-[#A79C95]"
                >
                  <Icon name="trash" size={13} />
                </button>
              </div>

              <div className="mt-3 grid grid-cols-3 gap-2">
                <label className="block">
                  <span className="text-[9px] text-[#9B918B]">Кол-во</span>
                  <NumberInput
                    value={line.orderedQty}
                    onValueChange={(value) => updateLine(index, { orderedQty: value })}
                    className="mt-1 h-9 px-2 text-[11px]"
                  />
                </label>
                <label className="block">
                  <span className="text-[9px] text-[#9B918B]">Цена, $</span>
                  <NumberInput
                    value={line.sourcePrice}
                    onValueChange={(value) => updateLine(index, { sourcePrice: value })}
                    className="mt-1 h-9 px-2 text-[11px]"
                  />
                </label>
                <label className="block">
                  <span className="text-[9px] text-[#9B918B]">Вес, кг</span>
                  <NumberInput
                    value={line.weightKg}
                    onValueChange={(value) => updateLine(index, { weightKg: value })}
                    className="mt-1 h-9 px-2 text-[11px]"
                  />
                </label>
              </div>

              <div className="mt-2.5 flex items-center justify-between border-t border-[#F3EDE9] pt-2 text-[10px]">
                <span className="text-[#8C817B]">
                  Себестоимость {formatMoney(computed.unitCost)} · продажа{" "}
                  {formatMoney(computed.salePrice)}
                </span>
                <span className="font-semibold">{formatMoney(computed.lineCostTotal)}</span>
              </div>
            </Card>
          );
        })}
      </div>

      <Card className="mt-4 p-4">
        <div className="flex items-center justify-between text-[11px]">
          <span className="text-[#8C817B]">Позиций</span>
          <span className="font-semibold">{lines.length}</span>
        </div>
        <div className="mt-1.5 flex items-center justify-between text-[11px]">
          <span className="text-[#8C817B]">Количество</span>
          <span className="font-semibold">{totalQty} шт.</span>
        </div>
        <div className="mt-2 flex items-center justify-between border-t border-[#F3EDE9] pt-2">
          <span className="text-[11.5px] font-semibold text-[#7C7069]">Сумма закупки</span>
          <span className="text-[16px] font-semibold text-[#A2596C]">{formatMoney(totalCost)}</span>
        </div>
      </Card>

      <div className="mt-3 flex gap-2">
        <Button variant="outline" full onClick={goBack} disabled={busy}>
          Отмена
        </Button>
        <Button full onClick={save} disabled={busy}>
          {busy ? "Сохраняем…" : existing ? "Сохранить заказ" : "Создать заказ"}
        </Button>
      </div>

      <ProductPicker
        open={pickerOpen}
        title="Товары каталога"
        onClose={() => setPickerOpen(false)}
        onPick={addProduct}
      />

      <Sheet
        open={customOpen}
        title="Новая позиция"
        onClose={() => setCustomOpen(false)}
        footer={
          <Button full onClick={addCustomLine}>
            Добавить в заказ
          </Button>
        }
      >
        <div className="space-y-3">
          <Field label="Наименование">
            <TextInput
              value={customName}
              onChange={(event) => setCustomName(event.target.value)}
              placeholder="Например: Love Pink Body Mist"
            />
          </Field>
          <div>
            <span className="mb-1.5 block text-[10px] font-semibold tracking-[0.05em] text-[#8C817B] uppercase">
              Категория
            </span>
            <div className="flex flex-wrap gap-2">
              {CATEGORY_IDS.map((item) => (
                <Chip
                  key={item}
                  active={customCategory === item}
                  onClick={() => setCustomCategory(item)}
                >
                  {CATEGORY_META[item].short}
                </Chip>
              ))}
            </div>
          </div>
          <Field label="Штрихкод">
            <TextInput
              value={customBarcode}
              onChange={(event) => setCustomBarcode(event.target.value)}
              placeholder="6675581000048"
              inputMode="numeric"
            />
          </Field>
          <div className="grid grid-cols-3 gap-2">
            <Field label="Кол-во">
              <NumberInput value={customQty} onValueChange={setCustomQty} />
            </Field>
            <Field label="Цена, $">
              <NumberInput value={customPrice} onValueChange={setCustomPrice} />
            </Field>
            <Field label="Вес, кг">
              <NumberInput value={customWeight} onValueChange={setCustomWeight} />
            </Field>
          </div>
          <div className="rounded-[14px] bg-[#FBF7F4] px-3 py-2.5">
            <p className="text-[10px] text-[#8C817B]">
              Себестоимость и цена продажи будут рассчитаны автоматически по текущим тарифам.
            </p>
          </div>
        </div>
      </Sheet>

      {existing && (
        <p className="mt-3 flex items-center justify-center gap-1.5 text-center text-[9.5px] text-[#AFA49E]">
          <Icon name="alert" size={12} /> Редактирование доступно только для черновика
          {existing.status !== "draft" && (
            <Badge tone="neutral">{existing.number}</Badge>
          )}
        </p>
      )}
      {!existing && (
        <p className="mt-3 text-center text-[9.5px] text-[#AFA49E]">
          {formatWeight(lines.reduce((sum, line) => sum + line.weightKg * line.orderedQty, 0))} общий
          вес партии
        </p>
      )}
    </div>
  );
}
