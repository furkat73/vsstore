import { useMemo, useState } from "react";
import { useAppStore } from "../state/AppStore";
import type { Navigate } from "../navigation";
import { Button, Card, EmptyState, Field, NumberInput, TextInput, TopBar } from "../ui/kit";
import { Icon } from "../ui/Icon";
import ProductPicker from "../components/ProductPicker";
import type { Product } from "../domain/types";
import { availableQty, formatMoney, formatQty } from "../domain/pricing";
import { createSale } from "../services/inventory";

interface CartLine {
  product: Product;
  qty: number;
}

export default function SaleFormScreen({
  productId,
  replace,
  goBack,
}: {
  productId?: string;
  replace: Navigate;
  goBack: () => void;
}) {
  const { products, db, refresh, toast } = useAppStore();
  const preselected = productId ? products.find((item) => item.id === productId) : undefined;

  const [customer, setCustomer] = useState("Розничный покупатель");
  const [note, setNote] = useState("");
  const [lines, setLines] = useState<CartLine[]>(
    preselected ? [{ product: preselected, qty: 1 }] : [],
  );
  const [pickerOpen, setPickerOpen] = useState(false);
  const [busy, setBusy] = useState(false);

  const total = useMemo(
    () => lines.reduce((sum, line) => sum + line.product.salePrice * line.qty, 0),
    [lines],
  );
  const totalQty = lines.reduce((sum, line) => sum + line.qty, 0);

  function addProduct(product: Product) {
    setPickerOpen(false);
    setLines((current) => {
      const index = current.findIndex((line) => line.product.id === product.id);
      if (index >= 0) {
        return current.map((line, position) =>
          position === index ? { ...line, qty: line.qty + 1 } : line,
        );
      }
      return [...current, { product, qty: 1 }];
    });
  }

  function changeQty(productIdValue: string, qty: number) {
    setLines((current) =>
      current.map((line) =>
        line.product.id === productIdValue
          ? { ...line, qty: Math.max(1, Math.min(qty, availableQty(line.product.stockQty, line.product.reservedQty))) }
          : line,
      ),
    );
  }

  async function submit() {
    if (!db) return;
    if (!lines.length) {
      toast("Добавьте товары в продажу");
      return;
    }
    setBusy(true);
    try {
      const sale = await createSale(db, {
        customer,
        note,
        lines: lines.map((line) => ({ productId: line.product.id, qty: line.qty })),
      });
      await refresh();
      toast(`Продажа ${sale.number} создана · создана задача на сборку`);
      replace({ name: "operation", id: sale.id });
    } catch (error) {
      toast(error instanceof Error ? error.message : "Не удалось создать продажу");
    } finally {
      setBusy(false);
    }
  }

  return (
    <div>
      <TopBar title="Новая продажа" subtitle="Резерв и сборка" onBack={goBack} />

      <Card className="space-y-3.5 p-4">
        <Field label="Покупатель">
          <TextInput value={customer} onChange={(event) => setCustomer(event.target.value)} />
        </Field>
        <Field label="Комментарий">
          <TextInput
            value={note}
            onChange={(event) => setNote(event.target.value)}
            placeholder="Доставка, самовывоз, адрес"
          />
        </Field>
      </Card>

      <div className="mt-5 flex items-end justify-between">
        <div>
          <p className="section-kicker">Корзина</p>
          <h2 className="section-title">Товары</h2>
        </div>
        <Button size="sm" variant="soft" icon="plus" onClick={() => setPickerOpen(true)}>
          Добавить
        </Button>
      </div>

      <div className="mt-3 space-y-2.5">
        {lines.length === 0 && (
          <EmptyState
            icon="tag"
            title="Корзина пуста"
            text="Добавьте товары из каталога. Продажа проверит свободный остаток и зарезервирует его."
            action={
              <Button icon="plus" size="sm" onClick={() => setPickerOpen(true)}>
                Выбрать товар
              </Button>
            }
          />
        )}

        {lines.map(({ product, qty }) => {
          const free = availableQty(product.stockQty, product.reservedQty);
          return (
            <Card key={product.id} className="p-3.5">
              <div className="flex items-start gap-2">
                <div className="min-w-0 flex-1">
                  <p className="truncate text-[12.5px] font-semibold">{product.name}</p>
                  <p className="mt-0.5 text-[9.5px] text-[#9B918B]">
                    свободно {formatQty(free)} шт. · {formatMoney(product.salePrice)}
                  </p>
                </div>
                <button
                  type="button"
                  onClick={() => setLines((current) => current.filter((line) => line.product.id !== product.id))}
                  aria-label="Удалить"
                  className="grid h-7 w-7 place-items-center rounded-full bg-[#F5EFEC] text-[#A79C95]"
                >
                  <Icon name="trash" size={13} />
                </button>
              </div>
              <div className="mt-3 flex items-center justify-between">
                <div className="flex items-center gap-2.5">
                  <button
                    type="button"
                    onClick={() => changeQty(product.id, qty - 1)}
                    className="grid h-8 w-8 place-items-center rounded-full bg-[#F1ECE8] text-[#6E645E]"
                    aria-label="Меньше"
                  >
                    <Icon name="minus" size={14} />
                  </button>
                  <input
                    value={qty}
                    onChange={(event) => changeQty(product.id, Number(event.target.value) || 1)}
                    inputMode="numeric"
                    className="h-8 w-10 rounded-lg border border-[#EAE2DD] text-center text-[12px] font-semibold outline-none"
                  />
                  <button
                    type="button"
                    onClick={() => changeQty(product.id, qty + 1)}
                    className="grid h-8 w-8 place-items-center rounded-full bg-[#F1ECE8] text-[#6E645E]"
                    aria-label="Больше"
                  >
                    <Icon name="plus" size={14} />
                  </button>
                </div>
                <span className="text-[13px] font-semibold">
                  {formatMoney(product.salePrice * qty)}
                </span>
              </div>
              {qty > free && (
                <p className="mt-2 text-[9.5px] text-[#B95F76]">
                  Недостаточно свободного остатка: доступно {formatQty(free)} шт.
                </p>
              )}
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
          <span className="text-[11.5px] font-semibold text-[#7C7069]">Сумма продажи</span>
          <span className="text-[17px] font-semibold text-[#A2596C]">{formatMoney(total)}</span>
        </div>
        <p className="mt-2 flex items-center gap-1.5 text-[9px] text-[#AFA49E]">
          <Icon name="alert" size={12} />
          После создания остаток будет зарезервирован и появится задача на сборку
        </p>
      </Card>

      <div className="mt-3 flex gap-2">
        <Button variant="outline" full onClick={goBack} disabled={busy}>
          Отмена
        </Button>
        <Button full onClick={submit} disabled={busy || lines.length === 0}>
          {busy ? "Создаём…" : "Создать продажу"}
        </Button>
      </div>

      <ProductPicker
        open={pickerOpen}
        title="Добавить товар в продажу"
        onClose={() => setPickerOpen(false)}
        onPick={addProduct}
      />
    </div>
  );
}
