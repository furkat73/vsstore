import { useMemo, useState } from "react";
import { useAppStore } from "../state/AppStore";
import type { Navigate } from "../navigation";
import { Badge, Button, Card, Chip, EmptyState, TextInput } from "../ui/kit";
import { Icon } from "../ui/Icon";
import { CATEGORY_IDS, CATEGORY_META, type Category } from "../domain/types";
import { availableQty, formatMoney, formatQty } from "../domain/pricing";

export default function ProductsScreen({ navigate }: { navigate: Navigate }) {
  const { products } = useAppStore();
  const [query, setQuery] = useState("");
  const [category, setCategory] = useState<Category | "all">("all");

  const visible = useMemo(() => {
    const search = query.trim().toLowerCase();
    return products.filter((product) => {
      const matchesCategory = category === "all" || product.category === category;
      const matchesSearch =
        !search ||
        `${product.name} ${product.description} ${product.sku} ${product.barcode}`
          .toLowerCase()
          .includes(search);
      return matchesCategory && matchesSearch;
    });
  }, [products, query, category]);

  return (
    <div>
      <div className="flex h-11 items-center gap-2.5 rounded-[14px] border border-[#EAE4DF] bg-white px-3.5">
        <Icon name="search" size={18} className="text-[#A79C95]" />
        <TextInput
          value={query}
          onChange={(event) => setQuery(event.target.value)}
          placeholder="Название, SKU или штрихкод"
          className="h-9 border-0 bg-transparent px-0 focus:ring-0"
        />
        {query && (
          <button
            type="button"
            onClick={() => setQuery("")}
            aria-label="Очистить"
            className="text-[#B2A8A2]"
          >
            <Icon name="close" size={16} />
          </button>
        )}
      </div>

      <div className="hide-scrollbar -mx-1 mt-3 flex gap-2 overflow-x-auto px-1 pb-1">
        <Chip active={category === "all"} onClick={() => setCategory("all")}>
          Все · {products.length}
        </Chip>
        {CATEGORY_IDS.map((id) => (
          <Chip key={id} active={category === id} onClick={() => setCategory(id)}>
            {CATEGORY_META[id].short} · {products.filter((item) => item.category === id).length}
          </Chip>
        ))}
      </div>

      <div className="mt-3 flex items-center justify-between">
        <p className="text-[10px] font-semibold text-[#9B918B]">
          {visible.length} позиций
        </p>
        <Button
          size="sm"
          variant="soft"
          icon="plus"
          onClick={() => navigate({ name: "productForm" })}
        >
          Новый товар
        </Button>
      </div>

      <div className="mt-3 space-y-2.5">
        {visible.map((product) => {
          const free = availableQty(product.stockQty, product.reservedQty);
          return (
            <Card
              key={product.id}
              className="flex items-center gap-3 p-3"
              onClick={() => navigate({ name: "product", id: product.id })}
            >
              <div className="grid h-[58px] w-[58px] shrink-0 place-items-center rounded-[15px] bg-gradient-to-br from-[#F6E9E5] to-[#EFE4E8] text-[#B27C87]">
                <Icon name={product.category === "perfume" ? "tag" : product.category === "pajamas" ? "layers" : "box"} size={22} />
              </div>
              <div className="min-w-0 flex-1">
                <p className="truncate text-[13.5px] font-semibold">{product.name}</p>
                <p className="mt-0.5 truncate text-[10px] text-[#9B928C]">
                  {product.description || CATEGORY_META[product.category].label}
                </p>
                <div className="mt-1 flex items-center gap-2">
                  <span className="text-[11px] font-semibold text-[#4F7563]">
                    {formatMoney(product.salePrice)}
                  </span>
                  <span className="text-[9px] text-[#B4A9A3]">·</span>
                  <span className="text-[10px] text-[#9B918B]">свободно {formatQty(free)}</span>
                </div>
              </div>
              <div className="flex flex-col items-end gap-1.5">
                <Badge tone={product.stockQty === 0 ? "rose" : free <= 3 ? "amber" : "green"}>
                  {formatQty(product.stockQty)} шт.
                </Badge>
                <span className="font-mono text-[9px] text-[#B4A9A3]">{product.sku}</span>
              </div>
            </Card>
          );
        })}

        {visible.length === 0 && (
          <EmptyState
            icon="search"
            title="Товары не найдены"
            text="Измените запрос или добавьте новую позицию в каталог."
            action={
              <Button icon="plus" onClick={() => navigate({ name: "productForm" })}>
                Добавить товар
              </Button>
            }
          />
        )}
      </div>
    </div>
  );
}
