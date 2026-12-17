import { useEffect, useMemo, useState } from "react";
import { useAppStore } from "../state/AppStore";
import type { Navigate } from "../navigation";
import { Badge, Button, TextInput } from "../ui/kit";
import { Icon } from "../ui/Icon";
import type { Product } from "../domain/types";
import { CATEGORY_META } from "../domain/types";
import type { OperationWithLines } from "../domain/types";
import { getOperation } from "../db/repositories/operations";
import { formatMoney, formatQty, formatWeight } from "../domain/pricing";
import { addProductToReceipt, attachBarcode, createReceiptDraft } from "../services/inventory";
import { findProductForScan, verifyShipmentScan } from "../services/inventory";
import { isNativePlatform, scanBarcodeWithCamera } from "../services/scanner";
import ProductPicker from "./ProductPicker";

type Stage = "ready" | "scanning" | "found" | "notfound";

export default function ScannerSheet({
  open,
  onClose,
  mode = "global",
  operationId,
  navigate,
}: {
  open: boolean;
  onClose: () => void;
  mode?: "global" | "receipt" | "shipment";
  operationId?: string;
  navigate: Navigate;
}) {
  const { db, products, operations, refresh, toast } = useAppStore();
  const [stage, setStage] = useState<Stage>("ready");
  const [product, setProduct] = useState<Product | null>(null);
  const [code, setCode] = useState("");
  const [error, setError] = useState("");
  const [qty, setQty] = useState(1);
  const [added, setAdded] = useState(0);
  const [pickerOpen, setPickerOpen] = useState(false);
  const [busy, setBusy] = useState(false);
  const [sessionOp, setSessionOp] = useState<OperationWithLines | null>(null);

  const operation = useMemo(
    () => operations.find((item) => item.id === operationId) ?? null,
    [operations, operationId],
  );

  useEffect(() => {
    let cancelled = false;
    if (!db || !operationId || !open) {
      setSessionOp(null);
      return;
    }
    void getOperation(db, operationId).then((data) => {
      if (!cancelled) setSessionOp(data);
    });
    return () => {
      cancelled = true;
    };
  }, [db, operationId, open, added, busy]);

  const sessionLines = sessionOp?.lines ?? [];

  const modeLabel =
    mode === "receipt"
      ? `Приход · ${operation?.number ?? ""}`
      : mode === "shipment"
        ? `Отгрузка · ${operation?.number ?? ""}`
        : "Поиск товара в локальной базе";

  function reset() {
    setStage("ready");
    setProduct(null);
    setError("");
    setCode("");
    setQty(1);
  }

  async function lookup(rawCode: string): Promise<Product | null> {
    if (!db) return null;
    const found = await findProductForScan(db, rawCode.trim());
    if (found) {
      setProduct(found);
      setStage("found");
      setError("");
    } else {
      setProduct(null);
      setStage("notfound");
      setError(`Штрихкод ${rawCode} не найден`);
    }
    return found;
  }

  async function runRealScan() {
    setStage("scanning");
    setError("");
    try {
      const value = await scanBarcodeWithCamera();
      if (!value) {
        setStage("ready");
        return;
      }
      setCode(value);
      await lookup(value);
    } catch (cause) {
      setStage("ready");
      setError(cause instanceof Error ? cause.message : "Не удалось отсканировать код");
    }
  }

  async function runDemoScan() {
    setStage("scanning");
    setError("");
    const pool =
      operation && mode !== "global"
        ? products.filter((item) => sessionLines.some((line) => line.productId === item.id))
        : products;
    const target =
      pool.find((item) => {
        if (!operation || mode !== "shipment") return true;
        const line = sessionLines.find((entry) => entry.productId === item.id);
        return line ? line.pickedQty < line.qty : false;
      }) ?? null;

    await new Promise((resolve) => setTimeout(resolve, 700));
    if (!target) {
      setStage("notfound");
      setError("В документе нет товаров для сканирования");
      return;
    }
    setCode(target.barcode);
    await lookup(target.barcode);
  }

  async function handleManualSubmit() {
    if (!code.trim()) return;
    await lookup(code);
  }

  async function confirm() {
    if (!product || !db) return;
    setBusy(true);
    try {
      if (mode === "receipt" && operationId) {
        await addProductToReceipt(db, operationId, product.id, qty);
        setAdded((value) => value + qty);
        toast(`${product.name}: +${qty} шт. в приход`);
      } else if (mode === "shipment" && operationId) {
        for (let index = 0; index < qty; index += 1) {
          await verifyShipmentScan(db, operationId, product.barcode || product.id);
        }
        setAdded((value) => value + qty);
        toast(`${product.name}: подтверждено ${qty} шт.`);
      }
      await refresh();
      reset();
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Не удалось выполнить операцию");
    } finally {
      setBusy(false);
    }
  }

  async function bindToProduct(picked: Product) {
    if (!db || !code) return;
    setPickerOpen(false);
    setBusy(true);
    try {
      await attachBarcode(db, picked.id, code);
      await refresh();
      toast(`Штрихкод привязан к «${picked.name}»`);
      await lookup(code);
    } catch (cause) {
      setError(cause instanceof Error ? cause.message : "Не удалось привязать штрихкод");
    } finally {
      setBusy(false);
    }
  }

  function createProduct() {
    onClose();
    navigate({ name: "productForm", presetBarcode: code });
  }

  function receiptDemoProduct() {
    if (!product || !db) return;
    setBusy(true);
    (async () => {
      try {
        const receipt = await createReceiptDraft(db, "Прямой приход");
        await addProductToReceipt(db, receipt.id, product.id, qty);
        await refresh();
        onClose();
        navigate({ name: "operation", id: receipt.id });
      } catch (cause) {
        setError(cause instanceof Error ? cause.message : "Не удалось создать приход");
      } finally {
        setBusy(false);
      }
    })();
  }

  if (!open) return null;

  const available = product ? product.stockQty - product.reservedQty : 0;

  return (
    <div className="absolute inset-0 z-50 flex flex-col bg-[#171515] text-white">
      <div className="flex items-center justify-between px-5 pb-3 pt-5">
        <button
          type="button"
          onClick={onClose}
          aria-label="Закрыть сканер"
          className="grid h-10 w-10 place-items-center rounded-full bg-white/10 transition active:scale-95"
        >
          <Icon name="close" size={19} />
        </button>
        <div className="text-center">
          <p className="text-[15px] font-semibold">Сканирование</p>
          <p className="mt-0.5 text-[10px] text-white/55">{modeLabel}</p>
        </div>
        <div className="w-10 text-right">
          {added > 0 && (
            <span className="rounded-full bg-white/12 px-2 py-1 text-[9px] font-semibold">
              +{added}
            </span>
          )}
        </div>
      </div>

      <div className="hide-scrollbar flex-1 overflow-y-auto px-5 pb-4">
        <div className="relative mx-auto mt-1 h-[300px] w-full max-w-[330px] overflow-hidden rounded-[26px] border border-white/10 bg-[#241F1D]">
          <img
            src={`${import.meta.env.BASE_URL}inventory-still-life.png`}
            alt=""
            className="h-full w-full object-cover opacity-35 blur-[1px]"
          />
          <div className="absolute inset-0 bg-gradient-to-b from-black/20 via-black/10 to-black/60" />

          {stage !== "found" && stage !== "notfound" && (
            <>
              <div className="absolute left-1/2 top-1/2 h-[190px] w-[260px] -translate-x-1/2 -translate-y-1/2">
                <i className="scan-corner corner-a" />
                <i className="scan-corner corner-b" />
                <i className="scan-corner corner-c" />
                <i className="scan-corner corner-d" />
                {stage === "scanning" && <div className="scan-line" />}
              </div>
              <div className="absolute inset-x-6 bottom-6 rounded-xl bg-white/92 px-3 py-2 backdrop-blur">
                <div className="barcode" />
                <p className="mt-1 text-center font-mono text-[9px] tracking-[0.24em] text-black">
                  {code || "6675581000017"}
                </p>
              </div>
            </>
          )}

          {(stage === "found" || stage === "notfound") && (
            <div className="absolute inset-0 flex items-center justify-center px-4">
              <div className="w-full rounded-[20px] bg-white p-4 text-[#292522] shadow-xl">
                {product && stage === "found" ? (
                  <>
                    <div className="flex items-center gap-1.5 text-[10px] font-semibold text-[#4E8C78]">
                      <Icon name="check" size={13} /> Товар найден в базе
                    </div>
                    <p className="mt-1.5 text-[16px] font-semibold leading-tight">{product.name}</p>
                    <p className="mt-1 text-[10px] text-[#9B918B]">
                      {CATEGORY_META[product.category].label} · {product.description}
                    </p>
                    <div className="mt-3 grid grid-cols-2 gap-2">
                      <div className="rounded-xl bg-[#FBF7F4] px-2.5 py-2">
                        <p className="text-[9px] text-[#9B918B]">Себестоимость</p>
                        <p className="mt-0.5 text-[11.5px] font-semibold">
                          {formatMoney(product.unitCost)}
                        </p>
                      </div>
                      <div className="rounded-xl bg-[#FBF7F4] px-2.5 py-2">
                        <p className="text-[9px] text-[#9B918B]">Цена продажи</p>
                        <p className="mt-0.5 text-[11.5px] font-semibold text-[#A2596C]">
                          {formatMoney(product.salePrice)}
                        </p>
                      </div>
                      <div className="rounded-xl bg-[#FBF7F4] px-2.5 py-2">
                        <p className="text-[9px] text-[#9B918B]">Вес</p>
                        <p className="mt-0.5 text-[11.5px] font-semibold">
                          {formatWeight(product.weightKg)}
                        </p>
                      </div>
                      <div className="rounded-xl bg-[#FBF7F4] px-2.5 py-2">
                        <p className="text-[9px] text-[#9B918B]">Остаток</p>
                        <p className="mt-0.5 text-[11.5px] font-semibold">
                          {formatQty(product.stockQty)} шт.{" "}
                          <span className="text-[9px] font-medium text-[#9B918B]">
                            / свободно {formatQty(Math.max(0, available))}
                          </span>
                        </p>
                      </div>
                    </div>
                    <p className="mt-2 font-mono text-[9.5px] tracking-[0.08em] text-[#A79C95]">
                      {product.barcode || "без штрихкода"} · {product.sku}
                    </p>
                  </>
                ) : (
                  <>
                    <div className="flex items-center gap-1.5 text-[10px] font-semibold text-[#C07D38]">
                      <Icon name="alert" size={13} /> Штрихкод не найден
                    </div>
                    <p className="mt-1.5 font-mono text-[15px] font-semibold tracking-[0.06em]">
                      {code}
                    </p>
                    <p className="mt-1 text-[10px] leading-4 text-[#9B918B]">
                      Создайте новую карточку товара или привяжите код к существующему товару.
                    </p>
                    <div className="mt-3 flex gap-2">
                      <Button
                        size="sm"
                        variant="outline"
                        full
                        onClick={() => setPickerOpen(true)}
                        disabled={busy}
                      >
                        Привязать
                      </Button>
                      <Button size="sm" full onClick={createProduct}>
                        Создать товар
                      </Button>
                    </div>
                  </>
                )}
              </div>
            </div>
          )}
        </div>

        {error && (
          <div className="mx-auto mt-3 flex max-w-[330px] items-start gap-2 rounded-[14px] border border-[#7A3B47] bg-[#3A2225] px-3 py-2.5">
            <Icon name="alert" size={15} className="mt-0.5 shrink-0 text-[#E29AA8]" />
            <p className="text-[10px] leading-4 text-[#F0C6CE]">{error}</p>
          </div>
        )}

        <div className="mt-4">
          {stage === "found" && product ? (
            <>
              <div className="flex items-center justify-between rounded-[16px] bg-white/8 px-3.5 py-3">
                <span className="text-[11px] text-white/70">Количество</span>
                <div className="flex items-center gap-3">
                  <button
                    type="button"
                    onClick={() => setQty((value) => Math.max(1, value - 1))}
                    className="grid h-8 w-8 place-items-center rounded-full bg-white/12"
                    aria-label="Меньше"
                  >
                    <Icon name="minus" size={14} />
                  </button>
                  <span className="min-w-6 text-center text-[15px] font-semibold">{qty}</span>
                  <button
                    type="button"
                    onClick={() => setQty((value) => value + 1)}
                    className="grid h-8 w-8 place-items-center rounded-full bg-white/12"
                    aria-label="Больше"
                  >
                    <Icon name="plus" size={14} />
                  </button>
                </div>
              </div>

              {mode === "global" && (
                <div className="mt-2 flex gap-2">
                  <Button
                    full
                    variant="outline"
                    className="!border-white/15 !bg-white/8 !text-white"
                    onClick={() => navigate({ name: "product", id: product.id })}
                  >
                    Карточка
                  </Button>
                  <Button full variant="primary" onClick={receiptDemoProduct} disabled={busy}>
                    В приход
                  </Button>
                </div>
              )}

              {mode !== "global" && (
                <div className="mt-2 flex gap-2">
                  <Button
                    full
                    variant="outline"
                    className="!border-white/15 !bg-white/8 !text-white"
                    onClick={reset}
                    disabled={busy}
                  >
                    Ещё товар
                  </Button>
                  <Button full onClick={confirm} disabled={busy}>
                    {mode === "receipt" ? "Добавить в приход" : "Подтвердить отгрузку"}
                  </Button>
                </div>
              )}
            </>
          ) : (
            <>
              <Button
                full
                size="lg"
                onClick={isNativePlatform() ? runRealScan : runDemoScan}
                disabled={stage === "scanning" || busy}
                className="!bg-white !text-[#282321]"
              >
                {stage === "scanning"
                  ? "Сканирование…"
                  : isNativePlatform()
                    ? "Сканировать камерой"
                    : "Сканировать (демо)"}
              </Button>
              <div className="mt-3 flex gap-2">
                <TextInput
                  value={code}
                  onChange={(event) => setCode(event.target.value)}
                  onKeyDown={(event) => {
                    if (event.key === "Enter") void handleManualSubmit();
                  }}
                  placeholder="Штрихкод или SKU"
                  className="!border-white/15 !bg-white/8 !text-white placeholder:!text-white/35"
                  inputMode="numeric"
                />
                <Button
                  variant="dark"
                  className="!bg-white/12"
                  onClick={handleManualSubmit}
                  disabled={!code.trim() || busy}
                >
                  Найти
                </Button>
              </div>
              <p className="mt-3 flex items-center justify-center gap-1.5 text-[9.5px] text-white/40">
                <Icon name="camera" size={12} />
                {isNativePlatform()
                  ? "Камера Android · ML Kit"
                  : "Превью: демо-сканирование или ручной ввод"}
              </p>
            </>
          )}
        </div>

        {mode === "receipt" && operation && (
          <div className="mt-4 rounded-[16px] border border-white/10 bg-white/5 px-3.5 py-3">
            <div className="flex items-center justify-between">
              <span className="text-[10px] text-white/55">В приходе</span>
              <span className="text-[10px] font-semibold text-white/80">
                {formatQty(sessionLines.reduce((sum, line) => sum + line.qty, 0))} шт.
              </span>
            </div>
            <div className="mt-2 space-y-1">
              {sessionLines.slice(0, 3).map((line) => (
                <div key={line.id} className="flex items-center justify-between text-[10px]">
                  <span className="truncate pr-2 text-white/60">{line.productName}</span>
                  <span className="font-semibold text-white/80">{line.qty}</span>
                </div>
              ))}
              {sessionLines.length === 0 && (
                <p className="text-[10px] text-white/35">Пока пусто — отсканируйте товар</p>
              )}
            </div>
          </div>
        )}

        {mode === "shipment" && operation && (
          <div className="mt-4 rounded-[16px] border border-white/10 bg-white/5 px-3.5 py-3">
            <div className="flex items-center justify-between">
              <span className="text-[10px] text-white/55">Проверено</span>
              <Badge tone="green">
                {formatQty(sessionLines.reduce((sum, line) => sum + line.pickedQty, 0))} /{" "}
                {formatQty(sessionLines.reduce((sum, line) => sum + line.qty, 0))}
              </Badge>
            </div>
            <div className="mt-2 space-y-1">
              {sessionLines.map((line) => (
                <div key={line.id} className="flex items-center justify-between text-[10px]">
                  <span className="truncate pr-2 text-white/60">{line.productName}</span>
                  <span className="font-semibold text-white/80">
                    {line.pickedQty}/{line.qty}
                  </span>
                </div>
              ))}
            </div>
          </div>
        )}
      </div>

      <ProductPicker
        open={pickerOpen}
        title="Привязать штрихкод к товару"
        onClose={() => setPickerOpen(false)}
        onPick={bindToProduct}
        emptyHint="Сначала добавьте товар в каталог"
      />
    </div>
  );
}
