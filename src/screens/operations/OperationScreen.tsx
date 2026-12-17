import { useCallback, useEffect, useState } from "react";
import { useAppStore } from "../../state/AppStore";
import type { Navigate } from "../../navigation";
import { Badge, TopBar } from "../../ui/kit";
import { Icon } from "../../ui/Icon";
import { OPERATION_META, OPERATION_STATUS_META, type OperationWithLines } from "../../domain/types";
import { formatDate } from "../../domain/pricing";
import { getOperation } from "../../db/repositories/operations";
import ScannerSheet from "../../components/ScannerSheet";
import ReceiptView from "./ReceiptView";
import SaleView from "./SaleView";
import PickView from "./PickView";
import ShipmentView from "./ShipmentView";

const TONES: Record<string, "green" | "amber" | "violet" | "neutral" | "rose"> = {
  draft: "neutral",
  in_progress: "amber",
  ready: "violet",
  done: "green",
  cancelled: "neutral",
};

export default function OperationScreen({
  id,
  navigate,
  goBack,
}: {
  id: string;
  navigate: Navigate;
  goBack: () => void;
}) {
  const { db, refresh } = useAppStore();
  const [operation, setOperation] = useState<OperationWithLines | null>(null);
  const [loading, setLoading] = useState(true);
  const [scanOpen, setScanOpen] = useState(false);

  const reload = useCallback(async () => {
    if (!db) return;
    const data = await getOperation(db, id);
    setOperation(data);
    setLoading(false);
  }, [db, id]);

  useEffect(() => {
    void reload();
  }, [reload]);

  if (loading) {
    return (
      <div>
        <TopBar title="Загружаем документ…" onBack={goBack} />
        <div className="space-y-2">
          {[0, 1, 2].map((index) => (
            <div key={index} className="h-20 animate-pulse rounded-[20px] bg-[#F1ECE8]" />
          ))}
        </div>
      </div>
    );
  }

  if (!operation) {
    return (
      <div>
        <TopBar title="Документ не найден" onBack={goBack} />
        <p className="rounded-[18px] border border-dashed border-[#DDD2CC] px-4 py-8 text-center text-[11px] text-[#9B918B]">
          Операция могла быть удалена или относится к другой базе.
        </p>
      </div>
    );
  }

  const viewProps = {
    operation,
    reload,
    navigate,
    goBack,
    onScan: () => setScanOpen(true),
  };

  const canScan =
    !["done", "cancelled"].includes(operation.status) &&
    (operation.kind === "receipt" || operation.kind === "shipment");

  return (
    <div>
      <TopBar
        title={`${OPERATION_META[operation.kind].label} ${operation.number}`}
        subtitle={formatDate(operation.createdAt, true)}
        onBack={goBack}
        right={
          <Badge tone={TONES[operation.status] ?? "neutral"}>
            {OPERATION_STATUS_META[operation.status].label}
          </Badge>
        }
      />

      <div className="mb-4 flex items-center gap-2 rounded-[14px] bg-[#FBF7F4] px-3.5 py-2.5">
        <Icon
          name={operation.kind === "receipt" ? "download" : operation.kind === "sale" ? "tag" : operation.kind === "pick" ? "layers" : "truck"}
          size={15}
          className="text-[#A2596C]"
        />
        <p className="flex-1 truncate text-[10px] text-[#8C817B]">
          {operation.partner || "Без контрагента"}
          {operation.note ? ` · ${operation.note}` : ""}
        </p>
      </div>

      {operation.kind === "receipt" && <ReceiptView {...viewProps} />}
      {operation.kind === "sale" && <SaleView {...viewProps} />}
      {operation.kind === "pick" && <PickView {...viewProps} />}
      {operation.kind === "shipment" && <ShipmentView {...viewProps} />}

      {canScan && (
        <ScannerSheet
          open={scanOpen}
          onClose={() => setScanOpen(false)}
          mode={operation.kind === "receipt" ? "receipt" : "shipment"}
          operationId={operation.id}
          navigate={navigate}
        />
      )}

      <button
        type="button"
        onClick={() => {
          void refresh();
          void reload();
        }}
        className="mt-3 flex w-full items-center justify-center gap-1.5 py-2 text-[9.5px] font-semibold text-[#AFA49E]"
      >
        <Icon name="refresh" size={12} /> Обновить документ
      </button>
    </div>
  );
}
