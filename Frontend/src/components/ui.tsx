import Link from "next/link";
import type { ReactNode } from "react";

export type Variant = "primary" | "secondary" | "danger" | "link";
const buttonStyle: Record<Variant, string> = {
  primary: "px-4 py-2 border bg-primary text-white border-primary",
  secondary: "px-4 py-2 border bg-surface text-ink border-line",
  danger: "px-4 py-2 border bg-surface text-danger border-danger",
  link: "py-1 text-primary",
};

// スマホ幅では、押せる範囲の高さを 44px にする（min-h-11）。PC 幅は元の高さのまま。
export const buttonClass = (variant: Variant = "primary", full = false) =>
  `inline-flex min-h-11 items-center justify-center rounded-md text-sm font-medium whitespace-nowrap md:min-h-0 ${buttonStyle[variant]} ${full ? "w-full" : "w-fit"}`;

export function Button({ children, variant = "primary", href, full }: { children: ReactNode; variant?: Variant; href?: string; full?: boolean }) {
  const cls = buttonClass(variant, full);
  if (href) return <Link href={href} className={cls}>{children}</Link>;
  return <button type="button" className={cls}>{children}</button>;
}

export type Tone = "neutral" | "info" | "success" | "warning" | "danger";
const badgeStyle: Record<Tone, string> = {
  neutral: "bg-bg text-sub",
  info: "bg-primary-soft text-primary",
  success: "bg-success-soft text-success",
  warning: "bg-warning-soft text-warning",
  danger: "bg-danger-soft text-danger",
};

export function Badge({ children, tone = "neutral" }: { children: ReactNode; tone?: Tone }) {
  return <span className={`inline-block rounded-full px-2 py-0.5 text-xs whitespace-nowrap ${badgeStyle[tone]}`}>{children}</span>;
}

export function Card({ children, title, action, className = "", id }: { children: ReactNode; title?: ReactNode; action?: ReactNode; className?: string; id?: string }) {
  return (
    <section id={id} className={`scroll-mt-4 rounded-[10px] border border-line bg-surface p-4 md:px-6 md:py-5 space-y-3 ${className}`}>
      {(title || action) && (
        <div className="flex items-center justify-between gap-3">
          <h2 className="text-[15px] font-bold">{title}</h2>
          {action}
        </div>
      )}
      {children}
    </section>
  );
}

export function PageHeader({ title, sub, children }: { title: string; sub?: string; children?: ReactNode }) {
  return (
    <div className="flex flex-wrap items-center justify-between gap-3">
      <div>
        <h1 className="text-lg md:text-2xl font-bold">{title}</h1>
        {sub && <p className="text-xs md:text-sm text-sub mt-1">{sub}</p>}
      </div>
      {children && <div className="flex items-center gap-2">{children}</div>}
    </div>
  );
}

export function Field({ label, value, className = "", readOnly, missing }: { label: string; value?: string; className?: string; readOnly?: boolean; missing?: boolean }) {
  return (
    <label className={`block ${className}`}>
      <span className="block text-xs text-sub mb-1.5">{label}{missing && <span className="ml-2 text-warning">● 入力もれ</span>}</span>
      <input defaultValue={value} readOnly={readOnly} className={`min-h-11 w-full rounded-md border px-3 py-2 text-sm md:min-h-0 ${missing ? "border-warning" : "border-line"} ${readOnly ? "bg-bg text-sub" : "bg-surface"}`} />
    </label>
  );
}

// 自動で入って、本人は変えられない値（学生番号、学科）
export function AutoValue({ label, children }: { label: string; children: ReactNode }) {
  return (
    <div className="rounded-md bg-bg px-3 py-2.5">
      <span className="block text-xs text-sub">{label}</span>
      {children}
    </div>
  );
}

export function Callout({ children, tone = "warning" }: { children: ReactNode; tone?: "warning" | "primary" }) {
  return <div className={`rounded-lg px-4 py-3 ${tone === "warning" ? "bg-warning-soft" : "bg-primary-soft"}`}>{children}</div>;
}

export function Note({ children }: { children: ReactNode }) {
  return <p className="text-xs text-sub">{children}</p>;
}

// 電話番号を誰がいつ見られるか。初回登録とプロフィールで同じ文を出す。
export function PhoneNote() {
  return (
    <Note>
      電話番号は、書類の責任者・代表者・役員の欄に入ります。書類に入った番号は、同じサークルの部員にも見えます。
      そのほかに見られるのは、緊急のときの全体の管理者（執行部）だけです。見るたびに、理由と日時が操作の記録に残ります。
    </Note>
  );
}

export type Column<T> = { header: string; cell: (row: T) => ReactNode; width?: string };

// PC 幅では表、スマホ幅では card の並びで出す。
export function DataList<T>({ rows, columns, card, rowKey }: { rows: T[]; columns: Column<T>[]; card: (row: T) => ReactNode; rowKey: (row: T) => string }) {
  return (
    <>
      <div className="hidden md:block overflow-hidden rounded-[10px] border border-line bg-surface">
        <table className="w-full text-sm">
          <thead>
            <tr className="bg-bg text-xs text-sub text-left">
              {columns.map((c) => (
                <th key={c.header} className={`px-4 py-2.5 font-normal ${c.width ?? ""}`}>{c.header}</th>
              ))}
            </tr>
          </thead>
          <tbody>
            {rows.map((r) => (
              <tr key={rowKey(r)} className="border-t border-line">
                {columns.map((c) => (
                  <td key={c.header} className="px-4 py-3 align-middle">{c.cell(r)}</td>
                ))}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <div className="md:hidden space-y-3">
        {rows.map((r) => (
          <div key={rowKey(r)}>{card(r)}</div>
        ))}
      </div>
    </>
  );
}

// スマホ幅の 1 件ぶんの card
export function Item({ title, badges, body, meta, actions, leading }: { title: ReactNode; badges?: ReactNode; body?: ReactNode; meta?: ReactNode; actions?: ReactNode; leading?: ReactNode }) {
  return (
    <div className="rounded-[10px] border border-line bg-surface px-4 py-3.5 space-y-2">
      <div className="flex items-start gap-2">
        {leading}
        <div className="flex-1 font-medium">{title}</div>
        {badges && <div className="flex flex-wrap justify-end gap-1.5">{badges}</div>}
      </div>
      {body && <div>{body}</div>}
      {meta && <div className="text-xs text-sub">{meta}</div>}
      {actions && <div className="-mb-2 flex flex-wrap items-center gap-x-3 gap-y-1 md:mb-0">{actions}</div>}
    </div>
  );
}

export function Actions({ children }: { children: ReactNode }) {
  return <div className="flex flex-wrap items-center gap-x-3 gap-y-1">{children}</div>;
}

export function RadioGroup({ label, name, options, value }: { label: string; name: string; options: string[]; value: string }) {
  return (
    <fieldset>
      <legend className="text-xs text-sub mb-2">{label}</legend>
      <div className="flex gap-5">
        {options.map((o) => (
          <label key={o} className="flex min-h-11 items-center gap-1.5 md:min-h-0">
            <input type="radio" name={name} defaultChecked={o === value} className="size-4 accent-primary" />
            {o}
          </label>
        ))}
      </div>
    </fieldset>
  );
}

export function KeepAfterGraduation({ value }: { value: boolean }) {
  const options = [
    { on: true, title: "残す", text: "過去の名簿に、氏名と学生番号がそのまま残ります。" },
    { on: false, title: "残さない", text: "過去の名簿では「匿名」と表示されます。履歴と操作の記録でも匿名になります。" },
  ];
  return (
    <fieldset className="space-y-2.5">
      <legend className="font-medium mb-2.5">卒業後にデータを残しますか</legend>
      {options.map((o) => (
        <label key={o.title} className="flex gap-2.5 rounded-lg border border-line px-3.5 py-3">
          <input type="radio" name="keep" defaultChecked={o.on === value} className="mt-1 size-4 accent-primary" />
          <span>
            <span className="block font-medium">{o.title}</span>
            <span className="block text-xs text-sub">{o.text}</span>
          </span>
        </label>
      ))}
    </fieldset>
  );
}
