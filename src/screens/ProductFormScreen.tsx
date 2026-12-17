import { useMemo, useState } from "react";
import { useAppStore } from "../state/AppStore";
import type { Navigate } from "../navigation";
import { Button, Card, Chip, Field, NumberInput, TextInput, TopBar } from "../ui/kit";
import { CATEGORY_IDS, CATEGORY_META, type Category } from "../domain/types";
import { formatMoney, formatWeight, priceProduct } from "../domain/pricing";
import { createProduct, saveProduct } from "../services/inventory";

export default function ProductFormScreen({
  id,
  presetBarcode,
  navigate,
  replace,
  goBack,
}: {
  id?: string;
  presetBarcode?: string;
  navigate: Navigate;
  replace: Navigate;
  goBack: () => void;
}) {
  const { products, settings, db, refresh, toast } = useAppStore();
  const existing = id ? products.find((item) => item.id === id) : undefined;

  const [name, setName] = useState(existing?.name ?? "");
  const [category, setCategory] = useState<Category>(existing?.category ?? "perfume");
  const [sku, setSku] = useState(existing?.sku ?? "");
  const [barcode, setBarcode] = useState(existing?.barcode ?? presetBarcode ?? "");
  const [description, setDescription] = useState(existing?.description ?? "");
  const [sourcePrice, setSourcePrice] = useState(existing?.sourcePrice ?? 0);
  const [weightKg, setWeightKg] = useState(existing?.weightKg ?? 0.3);
  const [fxRate, setFxRate] = useState(existing?.fxRateToUzs ?? settings.fxRateToUzs);
  const [logistics, setLogistics] = useState(
    existing?.logisticsRatePerKg ?? settings.logisticsRatePerKg,
  );
  const [markup, setMarkup] = useState(existing?.markupMultiplier ?? settings.markupMultiplier);
  const [extra, setExtra] = useState(existing?.extraCostPerUnit ?? settings.extraCostPerUnit);
  const [roundStep, setRoundStep] = useState(settings.roundStepUzs);
  const [stockQty, setStockQty] = useState(existing?.stockQty ?? 0);
  const [busy, setBusy] = useState(false);

  const breakdown = useMemo(
    () =>
      priceProduct({
        sourcePrice,
        fxRateToUzs: fxRate,
        weightKg,
        logisticsRatePerKg: logistics,
        markupMultiplier: markup,
        extraCostPerUnit: extra,
        roundStepUzs: roundStep,
      }),
    [sourcePrice, fxRate, weightKg, logistics, markup, extra, roundStep],
  );

  async function handleSave() {
    if (!db) return;
    if (!name.trim()) {
      toast("Укажите наименование товара");
      return;
    }
    setBusy(true);
    try {
      const input = {
        name,
        category,
        sku,
        barcode,
        description,
        sourcePrice,
        weightKg,
        fxRateToUzs: fxRate,
        logisticsRatePerKg: logistics,
        markupMultiplier: markup,
        extraCostPerUnit: extra,
        roundStepUzs: roundStep,
        stockQty,
      };
      const saved = existing
        ? await saveProduct(db, settings, existing, input)
        : await createProduct(db, settings, input);
      await refresh();
      toast(existing ? "Товар обновлён" : "Товар добавлен в каталог");
      replace({ name: "product", id: saved.id });
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось сохранить товар");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <TopBar
        title={existing ? "Редактирование" : "Новый товар"}
        subtitle="Каталог"
        onBack={goBack}
      />

      <Card className="space-y-3.5 p-4">
        <Field label="Наименование">
          <TextInput
            value={name}
            onChange={(event) => setName(event.target.value)}
            placeholder="Bare Vanilla"
            autoFocus={!existing}
          />
        </Field>

        <div>
          <span className="mb-1.5 block text-[10px] font-semibold tracking-[0.05em] text-[#8C817B] uppercase">
            Категория
          </span>
          <div className="flex flex-wrap gap-2">
            {CATEGORY_IDS.map((item) => (
              <Chip key={item} active={category === item} onClick={() => setCategory(item)}>
                {CATEGORY_META[item].label}
              </Chip>
            ))}
          </div>
        </div>

        <Field label="Описание" hint="Объём, размер, аромат — как на витрине">
          <TextInput
            value={description}
            onChange={(event) => setDescription(event.target.value)}
            placeholder="Парфюмированный спрей · 250 мл"
          />
        </Field>

        <div className="grid grid-cols-2 gap-3">
          <Field label="SKU">
            <TextInput
              value={sku}
              onChange={(event) => setSku(event.target.value)}
              placeholder="VS-PRF-010"
            />
          </Field>
          <Field label="Штрихкод">
            <TextInput
              value={barcode}
              onChange={(event) => setBarcode(event.target.value)}
              placeholder="6675581000017"
              inputMode="numeric"
            />
          </Field>
        </div>

        <div className="grid grid-cols-2 gap-3">
          <Field label="Цена закупки, $">
            <NumberInput value={sourcePrice} onValueChange={setSourcePrice} placeholder="24" />
          </Field>
          <Field label="Вес единицы, кг">
            <NumberInput value={weightKg} onValueChange={setWeightKg} placeholder="0.45" />
          </Field>
        </div>

        <Field
          label={existing ? "Остаток на складе" : "Начальный остаток"}
          hint={existing ? "Изменение остатка лучше делать через приход" : "Можно оставить 0 и принять товар через приход"}
        >
          <NumberInput value={stockQty} onValueChange={setStockQty} />
        </Field>
      </Card>

      <p className="section-kicker mt-5">Параметры расчёта</p>
      <h2 className="section-title mb-3">Себестоимость и цена</h2>

      <Card className="space-y-3.5 p-4">
        <div className="grid grid-cols-2 gap-3">
          <Field label="Курс USD → UZS">
            <NumberInput value={fxRate} onValueChange={setFxRate} />
          </Field>
          <Field label="Логистика за кг">
            <NumberInput value={logistics} onValueChange={setLogistics} />
          </Field>
          <Field label="Множитель наценки">
            <NumberInput value={markup} onValueChange={setMarkup} />
          </Field>
          <Field label="Прочие расходы">
            <NumberInput value={extra} onValueChange={setExtra} />
          </Field>
          <Field label="Шаг округления">
            <NumberInput value={roundStep} onValueChange={setRoundStep} />
          </Field>
        </div>

        <div className="rounded-[16px] bg-[#FBF7F4] p-3.5">
          <div className="flex items-center justify-between text-[11px]">
            <span className="text-[#8C817B]">Товар</span>
            <span className="font-semibold">{formatMoney(breakdown.goodsCostUzs)}</span>
          </div>
          <div className="mt-1.5 flex items-center justify-between text-[11px]">
            <span className="text-[#8C817B]">Логистика · {formatWeight(weightKg)}</span>
            <span className="font-semibold">{formatMoney(breakdown.logisticsCostUzs)}</span>
          </div>
          {extra > 0 && (
            <div className="mt-1.5 flex items-center justify-between text-[11px]">
              <span className="text-[#8C817B]">Прочие расходы</span>
              <span className="font-semibold">{formatMoney(extra)}</span>
            </div>
          )}
          <div className="mt-2 border-t border-[#EDE4DE] pt-2">
            <div className="flex items-center justify-between">
              <span className="text-[11.5px] font-semibold text-[#7C7069]">Себестоимость</span>
              <span className="text-[13px] font-semibold">{formatMoney(breakdown.unitCost)}</span>
            </div>
            <div className="mt-1.5 flex items-center justify-between">
              <span className="text-[11.5px] font-semibold text-[#7C7069]">Цена продажи</span>
              <span className="text-[16px] font-semibold text-[#A2596C]">
                {formatMoney(breakdown.salePrice)}
              </span>
            </div>
            <p className="mt-1 text-right text-[9.5px] text-[#9B918B]">
              маржа {formatMoney(breakdown.marginUzs)} · {Math.round(breakdown.marginPercent)}%
            </p>
          </div>
        </div>
      </Card>

      <div className="mt-4 flex gap-2">
        <Button variant="outline" full onClick={goBack} disabled={busy}>
          Отмена
        </Button>
        <Button full onClick={handleSave} disabled={busy}>
          {busy ? "Сохраняем…" : existing ? "Сохранить" : "Добавить товар"}
        </Button>
      </div>

      {existing && (
        <button
          type="button"
          onClick={() => navigate({ name: "product", id: existing.id })}
          className="mt-4 w-full text-center text-[10px] font-semibold text-[#A79C95]"
        >
          Вернуться к карточке товара
        </button>
      )}
    </div>
  );
}
