import { useAppStore } from "../state/AppStore";
import { Badge, Card, TopBar } from "../ui/kit";
import { Icon } from "../ui/Icon";
import { LATEST_SCHEMA_VERSION } from "../db/schema";
import { DEFAULT_PRICING } from "../domain/pricing";

export default function AboutScreen({ goBack }: { goBack: () => void }) {
  const { backend, settings, operations, products } = useAppStore();

  return (
    <div>
      <TopBar title="О приложении" subtitle="Victoria’s Secret Inventory" onBack={goBack} />

      <Card className="p-4">
        <div className="flex items-center gap-3">
          <span className="grid h-12 w-12 place-items-center rounded-2xl bg-[#332D2A] text-white">
            <Icon name="box" size={22} />
          </span>
          <div>
            <p className="text-[14px] font-semibold">Складской учёт</p>
            <p className="mt-0.5 text-[9.5px] text-[#9B918B]">Версия 1.0.0 · Android</p>
          </div>
        </div>
        <div className="mt-3 flex flex-wrap gap-1.5">
          <Badge tone={backend === "native" ? "green" : "amber"}>
            {backend === "native" ? "SQLite · Android" : "SQLite · WASM (превью)"}
          </Badge>
          <Badge tone="neutral">схема v{LATEST_SCHEMA_VERSION}</Badge>
          <Badge tone="violet">offline</Badge>
        </div>
      </Card>

      <Card className="mt-3 divide-y divide-[#F3EDE9]">
        {[
          ["Товаров в базе", String(products.length)],
          ["Операций", String(operations.length)],
          ["Курс USD → UZS", settings.fxRateToUzs.toLocaleString("ru-RU")],
          ["Логистика за кг", settings.logisticsRatePerKg.toLocaleString("ru-RU")],
          ["Множитель наценки", `× ${settings.markupMultiplier}`],
          ["Шаг округления", `${settings.roundStepUzs.toLocaleString("ru-RU")} сум`],
        ].map(([label, value]) => (
          <div key={label} className="flex items-center justify-between px-4 py-3">
            <span className="text-[11px] text-[#8C817B]">{label}</span>
            <span className="text-[11.5px] font-semibold">{value}</span>
          </div>
        ))}
      </Card>

      <Card className="mt-3 p-4">
        <p className="text-[10px] font-semibold text-[#4A423E]">Как это работает</p>
        <ul className="mt-2 space-y-1.5 text-[9.5px] leading-4 text-[#8C817B]">
          <li>
            • Себестоимость = цена закупки × курс + вес × тариф логистики + прочие расходы (
            {DEFAULT_PRICING.roundStepUzs.toLocaleString("ru-RU")} сум по умолчанию).
          </li>
          <li>• Цена продажи = себестоимость × наценка, округлённая вверх.</li>
          <li>• Приход пересчитывает средневзвешенную себестоимость остатка.</li>
          <li>• Продажа резервирует остаток, сборка готовит, отгрузка списывает.</li>
          <li>• Данные не покидают устройство: сеть не используется.</li>
        </ul>
      </Card>

      <p className="mt-5 text-center text-[9px] leading-4 text-[#AFA49E]">
        Сканирование штрихкодов: ML Kit через @capacitor-mlkit/barcode-scanning
        <br />
        Сборка: vite build → cap sync android
      </p>
    </div>
  );
}
