import { useMemo, useState } from "react";
import { useAppStore } from "../state/AppStore";
import { Badge, Chip, Sheet, TextInput } from "../ui/kit";
import { Icon } from "../ui/Icon";
import { CATEGORY_IDS, CATEGORY_META, type Category, type Product } from "../domain/types";
import { availableQty, formatMoney, formatQty } from "../domain/pricing";

export default function ProductPicker({
  open,
  title = "Выбрать товар",
  onClose,
  onPick,
  emptyHint,
}: {
  open: boolean;
  title?: string;
  onClose: () => void;
  onPick: (product: Product) => void;
  emptyHint?: string;
}) {
  const { products } = useAppStore();
  const [query, setQuery] = useState("");
  const [category, setCategory] = useState<Category | "all">("all");

  const visible = useMemo(() => {
    const search = query.trim().toLowerCase();
    return products.filter((product) => {
      const matchesCategory = category === "all" || product.category === category;
      const matchesSearch =
        !search ||
        `${product.name} ${product.sku} ${product.barcode}`.toLowerCase().includes(search);
      return matchesCategory && matchesSearch;
    });
  }, [products, query, category]);

  return (
    <Sheet open={open} title={title} onClose={onClose} full>
      <div className="flex h-11 items-center gap-2.5 rounded-[13px] border border-[#EAE4DF] bg-white px-3.5">
        <Icon name="search" size={17} className="text-[#A79C95]" />
        <TextInput
          value={query}
          onChange={(event) => setQuery(event.target.value)}
          placeholder="Название, SKU или штрихкод"
          className="h-9 border-0 bg-transparent px-0 text-[12px] focus:ring-0"
        />
      </div>

      <div className="hide-scrollbar mt-3 flex gap-2 overflow-x-auto pb-1">
        <Chip active={category === "all"} onClick={() => setCategory("all")}>
          Все
        </Chip>
        {CATEGORY_IDS.map((id) => (
          <Chip key={id} active={category === id} onClick={() => setCategory(id)}>
            {CATEGORY_META[id].short}
          </Chip>
        ))}
      </div>

      <div className="mt-3 space-y-2 pb-4">
        {visible.map((product) => {
          const free = availableQty(product.stockQty, product.reservedQty);
          return (
            <button
              key={product.id}
              type="button"
              onClick={() => onPick(product)}
              className="flex w-full items-center gap-3 rounded-[16px] border border-[#EDE6E1] bg-white p-3 text-left transition active:scale-[0.99]"
            >
              <span className="grid h-10 w-10 shrink-0 place-items-center rounded-xl bg-[#F6EDE9] text-[#B27C87]">
                <Icon name="box" size={17} />
              </span>
              <span className="min-w-0 flex-1">
                <span className="block truncate text-[12.5px] font-semibold">{product.name}</span>
                <span className="mt-0.5 block truncate text-[10px] text-[#9B918B]">
                  {product.sku} · {CATEGORY_META[product.category].short}
                </span>
              </span>
              <span className="flex flex-col items-end gap-1">
                <span className="text-[11px] font-semibold">{formatMoney(product.salePrice)}</span>
                <Badge tone={free > 3 ? "green" : free > 0 ? "amber" : "rose"}>
                  {formatQty(free)}
                </Badge>
              </span>
            </button>
          );
        })}
        {visible.length === 0 && (
          <p className="py-8 text-center text-[11px] text-[#9B918B]">
            {emptyHint ?? "Ничего не найдено"}
          </p>
        )}
      </div>
    </Sheet>
  );
}
