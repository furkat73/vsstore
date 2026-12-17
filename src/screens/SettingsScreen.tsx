import { useState } from "react";
import { useAppStore } from "../state/AppStore";
import { Button, Card, Field, NumberInput, TextInput, TopBar } from "../ui/kit";
import { Icon } from "../ui/Icon";
import { formatMoney, formatWeight, priceProduct } from "../domain/pricing";

export default function SettingsScreen({ goBack }: { goBack: () => void }) {
  const { settings, updateSettings, toast } = useAppStore();

  const [fxRate, setFxRate] = useState(settings.fxRateToUzs);
  const [logistics, setLogistics] = useState(settings.logisticsRatePerKg);
  const [markup, setMarkup] = useState(settings.markupMultiplier);
  const [extra, setExtra] = useState(settings.extraCostPerUnit);
  const [roundStep, setRoundStep] = useState(settings.roundStepUzs);
  const [warehouse, setWarehouse] = useState(settings.warehouse);
  const [manager, setManager] = useState(settings.managerName);
  const [company, setCompany] = useState(settings.companyName);
  const [busy, setBusy] = useState(false);

  const example = priceProduct({
    sourcePrice: 24,
    fxRateToUzs: fxRate,
    weightKg: 0.45,
    logisticsRatePerKg: logistics,
    markupMultiplier: markup,
    extraCostPerUnit: extra,
    roundStepUzs: roundStep,
  });

  async function save() {
    setBusy(true);
    try {
      await updateSettings({
        fxRateToUzs: fxRate,
        logisticsRatePerKg: logistics,
        markupMultiplier: markup,
        extraCostPerUnit: extra,
        roundStepUzs: roundStep,
        warehouse,
        managerName: manager,
        companyName: company,
      });
      toast("Параметры сохранены в SQLite");
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось сохранить параметры");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <TopBar title="Параметры расчёта" subtitle="Настройки" onBack={goBack} />

      <Card className="space-y-3.5 p-4">
        <Field label="Компания">
          <TextInput value={company} onChange={(event) => setCompany(event.target.value)} />
        </Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label="Менеджер">
            <TextInput value={manager} onChange={(event) => setManager(event.target.value)} />
          </Field>
          <Field label="Склад">
            <TextInput value={warehouse} onChange={(event) => setWarehouse(event.target.value)} />
          </Field>
        </div>
      </Card>

      <p className="section-kicker mt-5">Экономика</p>
      <h2 className="section-title mb-3">Формула цены</h2>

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

        <div className="rounded-[15px] bg-[#F8F4F1] p-3">
          <p className="text-[9px] font-semibold tracking-[0.08em] text-[#A7837D] uppercase">
            Пример · Bare Vanilla 250 мл
          </p>
          <div className="mt-2 grid grid-cols-2 gap-2 text-[10px]">
            <span className="text-[#8C817B]">Товар $24,00</span>
            <span className="text-right font-semibold">{formatMoney(example.goodsCostUzs)}</span>
            <span className="text-[#8C817B]">Логистика {formatWeight(0.45)}</span>
            <span className="text-right font-semibold">{formatMoney(example.logisticsCostUzs)}</span>
            <span className="text-[#8C817B]">Себестоимость</span>
            <span className="text-right font-semibold">{formatMoney(example.unitCost)}</span>
            <span className="text-[#8C817B]">Цена продажи</span>
            <span className="text-right font-semibold text-[#A2596C]">
              {formatMoney(example.salePrice)}
            </span>
          </div>
        </div>

        <p className="flex items-start gap-1.5 text-[9.5px] leading-4 text-[#A79C95]">
          <Icon name="alert" size={13} className="mt-0.5 shrink-0" />
          Тариф применяется к новым товарам и заказам. Себестоимость уже принятого товара
          пересчитывается средневзвешенно при следующем приходе.
        </p>
      </Card>

      <Button full className="mt-4" onClick={save} disabled={busy}>
        {busy ? "Сохраняем…" : "Сохранить параметры"}
      </Button>
    </div>
  );
}
