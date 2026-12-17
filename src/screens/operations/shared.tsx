import type { ReactNode } from "react";
import type { Navigate } from "../../navigation";
import type { OperationWithLines } from "../../domain/types";
import { formatMoney, formatQty } from "../../domain/pricing";
import { Card, ProgressBar } from "../../ui/kit";

export interface OperationViewProps {
  operation: OperationWithLines;
  reload: () => Promise<void>;
  navigate: Navigate;
  onScan: () => void;
  goBack: () => void;
}

export function LinesProgress({ current, total }: { current: number; total: number }) {
  const percent = total ? (current / total) * 100 : 0;
  return (
    <div className="mt-2">
      <ProgressBar value={percent} tone={percent >= 100 ? "green" : "rose"} />
      <p className="mt-1.5 text-[10px] text-[#9B918B]">
        {formatQty(current)} из {formatQty(total)} шт. · {Math.round(percent)}%
      </p>
    </div>
  );
}

export function OperationLineRow({
  name,
  subtitle,
  qty,
  price,
  right,
}: {
  name: string;
  subtitle?: string;
  qty: number;
  price: number;
  right?: ReactNode;
}) {
  return (
    <Card className="p-3.5">
      <div className="flex items-start gap-2">
        <div className="min-w-0 flex-1">
          <p className="truncate text-[12px] font-semibold">{name}</p>
          {subtitle && <p className="mt-0.5 text-[9.5px] text-[#9B918B]">{subtitle}</p>}
        </div>
        <div className="shrink-0 text-right">
          <p className="text-[11.5px] font-semibold">{formatQty(qty)} шт.</p>
          <p className="mt-0.5 text-[9.5px] text-[#9B918B]">{formatMoney(price * qty)}</p>
        </div>
      </div>
      {right && <div className="mt-2.5 flex items-center justify-between border-t border-[#F3EDE9] pt-2.5">{right}</div>}
    </Card>
  );
}

export function Stepper({
  value,
  onChange,
  min = 0,
  max = 9999,
}: {
  value: number;
  onChange: (value: number) => void;
  min?: number;
  max?: number;
}) {
  return (
    <div className="flex items-center gap-2">
      <button
        type="button"
        onClick={() => onChange(Math.max(min, value - 1))}
        aria-label="Меньше"
        className="grid h-7 w-7 place-items-center rounded-full bg-[#F1ECE8] text-[#6E645E] active:scale-95"
      >
        <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round">
          <path d="M5 12h14" />
        </svg>
      </button>
      <span className="min-w-6 text-center text-[12px] font-semibold">{value}</span>
      <button
        type="button"
        onClick={() => onChange(Math.min(max, value + 1))}
        aria-label="Больше"
        className="grid h-7 w-7 place-items-center rounded-full bg-[#F1ECE8] text-[#6E645E] active:scale-95"
      >
        <svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round">
          <path d="M12 5v14M5 12h14" />
        </svg>
      </button>
    </div>
  );
}
