import type { ButtonHTMLAttributes, InputHTMLAttributes, ReactNode } from "react";
import { Icon, type IconName } from "./Icon";

export function cn(...values: Array<string | false | null | undefined>): string {
  return values.filter(Boolean).join(" ");
}

export type Tone = "neutral" | "rose" | "green" | "amber" | "violet" | "blue";

const TONE_CLASSES: Record<Tone, string> = {
  neutral: "bg-[#F1EEEB] text-[#8A7F78]",
  rose: "bg-[#FBE8EC] text-[#B95F76]",
  green: "bg-[#E6F1ED] text-[#4E8C78]",
  amber: "bg-[#FFF0DC] text-[#C07D38]",
  violet: "bg-[#EEE7FA] text-[#7D62AE]",
  blue: "bg-[#E7EDF9] text-[#5778AD]",
};

export function Badge({
  tone = "neutral",
  children,
  className,
}: {
  tone?: Tone;
  children: ReactNode;
  className?: string;
}) {
  return (
    <span
      className={cn(
        "inline-flex items-center gap-1 rounded-full px-2.5 py-1 text-[10px] font-semibold whitespace-nowrap",
        TONE_CLASSES[tone],
        className,
      )}
    >
      {children}
    </span>
  );
}

type ButtonVariant = "primary" | "outline" | "soft" | "ghost" | "dark";
type ButtonSize = "sm" | "md" | "lg";

const VARIANT_CLASSES: Record<ButtonVariant, string> = {
  primary: "bg-[#A95E72] text-white shadow-[0_8px_18px_rgba(169,94,114,0.24)]",
  outline: "border border-[#E1D8D3] bg-white text-[#3A3330]",
  soft: "bg-[#F5E7EA] text-[#A2596C]",
  ghost: "text-[#8A7F78]",
  dark: "bg-[#322D2A] text-white",
};

const SIZE_CLASSES: Record<ButtonSize, string> = {
  sm: "h-9 px-3 text-[11px] rounded-[11px] gap-1.5",
  md: "h-11 px-4 text-[12px] rounded-[14px] gap-2",
  lg: "h-13 px-5 text-[13px] rounded-[16px] gap-2",
};

export function Button({
  variant = "primary",
  size = "md",
  full,
  icon,
  className,
  children,
  ...rest
}: ButtonHTMLAttributes<HTMLButtonElement> & {
  variant?: ButtonVariant;
  size?: ButtonSize;
  full?: boolean;
  icon?: IconName;
}) {
  return (
    <button
      type="button"
      className={cn(
        "inline-flex items-center justify-center font-semibold transition active:scale-[0.985] disabled:opacity-45 disabled:active:scale-100",
        VARIANT_CLASSES[variant],
        SIZE_CLASSES[size],
        full && "w-full",
        className,
      )}
      {...rest}
    >
      {icon && <Icon name={icon} size={size === "sm" ? 15 : 17} />}
      {children}
    </button>
  );
}

export function Card({
  children,
  className,
  onClick,
}: {
  children: ReactNode;
  className?: string;
  onClick?: () => void;
}) {
  const base = cn(
    "rounded-[20px] border border-[#ECE5E0] bg-white",
    onClick && "w-full text-left transition active:scale-[0.995]",
    className,
  );
  if (onClick) {
    return (
      <button type="button" onClick={onClick} className={base}>
        {children}
      </button>
    );
  }
  return <div className={base}>{children}</div>;
}

export function Chip({
  active,
  children,
  onClick,
  className,
}: {
  active?: boolean;
  children: ReactNode;
  onClick?: () => void;
  className?: string;
}) {
  return (
    <button
      type="button"
      onClick={onClick}
      aria-pressed={active}
      className={cn(
        "shrink-0 rounded-full px-3.5 py-2 text-[10px] font-semibold transition active:scale-95",
        active
          ? "bg-[#A95E72] text-white shadow-[0_4px_12px_rgba(169,94,114,0.22)]"
          : "border border-[#E5DDD8] bg-white text-[#5C534E]",
        className,
      )}
    >
      {children}
    </button>
  );
}

export function TopBar({
  title,
  subtitle,
  onBack,
  right,
}: {
  title: string;
  subtitle?: string;
  onBack?: () => void;
  right?: ReactNode;
}) {
  return (
    <div className="mb-4 flex items-start gap-3 pt-1">
      {onBack && (
        <button
          type="button"
          onClick={onBack}
          aria-label="Назад"
          className="mt-0.5 grid h-9 w-9 shrink-0 place-items-center rounded-full border border-[#EAE2DD] bg-white text-[#4D4641] transition active:scale-95"
        >
          <Icon name="back" size={17} />
        </button>
      )}
      <div className="min-w-0 flex-1">
        <p className="section-kicker">{subtitle ?? "Victoria’s Secret"}</p>
        <h1 className="mt-1 truncate text-[21px] font-semibold tracking-[-0.03em]">{title}</h1>
      </div>
      {right}
    </div>
  );
}

export function Field({
  label,
  hint,
  children,
  className,
}: {
  label: string;
  hint?: string;
  children: ReactNode;
  className?: string;
}) {
  return (
    <label className={cn("block", className)}>
      <span className="mb-1.5 block text-[10px] font-semibold tracking-[0.05em] text-[#8C817B] uppercase">
        {label}
      </span>
      {children}
      {hint && <span className="mt-1 block text-[10px] text-[#A79C95]">{hint}</span>}
    </label>
  );
}

export function TextInput({
  className,
  ...rest
}: InputHTMLAttributes<HTMLInputElement>) {
  const { type = "text", ...props } = rest;
  return (
    <input
      type={type}
      className={cn(
        "h-11 w-full rounded-[13px] border border-[#E6DDD8] bg-white px-3.5 text-[13px] font-medium text-[#2C2724] outline-none transition placeholder:text-[#B6ACA6] focus:border-[#C894A2] focus:ring-2 focus:ring-[#F3DDE3]",
        className,
      )}
      {...props}
    />
  );
}

export function NumberInput({
  value,
  onValueChange,
  ...rest
}: Omit<InputHTMLAttributes<HTMLInputElement>, "value" | "onChange"> & {
  value: number;
  onValueChange: (value: number) => void;
}) {
  return (
    <TextInput
      inputMode="decimal"
      value={Number.isFinite(value) ? String(value) : ""}
      onChange={(event) => {
        const parsed = Number.parseFloat(event.target.value.replace(",", "."));
        onValueChange(Number.isFinite(parsed) ? parsed : 0);
      }}
      {...rest}
    />
  );
}

export function ProgressBar({ value, tone = "rose" }: { value: number; tone?: Tone }) {
  const percent = Math.min(100, Math.max(0, value));
  const colors: Record<Tone, string> = {
    neutral: "bg-[#B9AFA9]",
    rose: "bg-[#B97083]",
    green: "bg-[#5E947F]",
    amber: "bg-[#C58B4A]",
    violet: "bg-[#8B75BA]",
    blue: "bg-[#6A87B8]",
  };
  return (
    <div className="h-1.5 w-full overflow-hidden rounded-full bg-[#EFE9E5]">
      <div
        className={cn("h-full rounded-full transition-all", colors[tone])}
        style={{ width: `${percent}%` }}
      />
    </div>
  );
}

export function EmptyState({
  icon = "box",
  title,
  text,
  action,
}: {
  icon?: IconName;
  title: string;
  text?: string;
  action?: ReactNode;
}) {
  return (
    <div className="flex flex-col items-center rounded-[22px] border border-dashed border-[#DDD2CC] px-6 py-10 text-center">
      <span className="grid h-12 w-12 place-items-center rounded-2xl bg-[#F3EEEB] text-[#A79C95]">
        <Icon name={icon} size={22} />
      </span>
      <p className="mt-3 text-[13px] font-semibold text-[#4A423E]">{title}</p>
      {text && <p className="mt-1 max-w-[260px] text-[11px] leading-4 text-[#9B918B]">{text}</p>}
      {action && <div className="mt-4">{action}</div>}
    </div>
  );
}

export function Sheet({
  open,
  title,
  onClose,
  children,
  footer,
  full,
}: {
  open: boolean;
  title?: string;
  onClose: () => void;
  children: ReactNode;
  footer?: ReactNode;
  full?: boolean;
}) {
  if (!open) return null;
  return (
    <div className="absolute inset-0 z-40 flex items-end bg-black/40" onClick={onClose}>
      <div
        className={cn(
          "flex w-full flex-col rounded-t-[28px] bg-[#FBFAF8] transition",
          full ? "h-[92%]" : "max-h-[88%]",
        )}
        onClick={(event) => event.stopPropagation()}
      >
        <div className="shrink-0 px-5 pt-3">
          <div className="mx-auto mb-3 h-1 w-10 rounded-full bg-[#DDD4CE]" />
          {title && (
            <div className="mb-2 flex items-center justify-between">
              <h2 className="text-[17px] font-semibold tracking-[-0.02em]">{title}</h2>
              <button
                type="button"
                onClick={onClose}
                aria-label="Закрыть"
                className="grid h-8 w-8 place-items-center rounded-full bg-[#F1ECE8] text-[#6E645E]"
              >
                <Icon name="close" size={16} />
              </button>
            </div>
          )}
        </div>
        <div className="hide-scrollbar min-h-0 flex-1 overflow-y-auto px-5 pb-4">{children}</div>
        {footer && (
          <div className="shrink-0 border-t border-[#EEE7E2] bg-[#FBFAF8] px-5 pb-6 pt-3">
            {footer}
          </div>
        )}
      </div>
    </div>
  );
}

export function SectionHeading({
  kicker,
  title,
  action,
}: {
  kicker: string;
  title: string;
  action?: ReactNode;
}) {
  return (
    <div className="mb-3 flex items-end justify-between">
      <div>
        <p className="section-kicker">{kicker}</p>
        <h2 className="section-title">{title}</h2>
      </div>
      {action}
    </div>
  );
}

export function Segmented<T extends string>({
  value,
  options,
  onChange,
}: {
  value: T;
  options: { value: T; label: string; count?: number }[];
  onChange: (value: T) => void;
}) {
  return (
    <div className="hide-scrollbar -mx-1 flex gap-1.5 overflow-x-auto px-1 pb-1">
      {options.map((option) => {
        const active = option.value === value;
        return (
          <button
            key={option.value}
            type="button"
            onClick={() => onChange(option.value)}
            className={cn(
              "shrink-0 rounded-full px-3.5 py-2 text-[10px] font-semibold transition",
              active
                ? "bg-[#322D2A] text-white"
                : "border border-[#E5DDD8] bg-white text-[#5C534E]",
            )}
          >
            {option.label}
            {typeof option.count === "number" && option.count > 0 && (
              <span className={cn("ml-1", active ? "text-white/65" : "text-[#B0A59F]")}>
                {option.count}
              </span>
            )}
          </button>
        );
      })}
    </div>
  );
}
