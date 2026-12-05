// 入力欄1つぶんの値を、読むだけの形で出す（確認して確定の画面）。値の形は FieldInput.tsx の先頭を見る。
import type { ReactNode } from "react";
import { dayCount, dayDate, moneyTotal, partLabel, showDateTime, yen, type Content, type FieldDef, type MemberRow } from "@/lib/documents";

const str = (value: unknown) => (value === null || value === undefined ? "" : String(value));
const empty = <span className="text-sub">（空）</span>;

function Row({ label, children, missing }: { label: string; children: ReactNode; missing?: boolean }) {
  return (
    <div className="flex gap-3 md:gap-4">
      <dt className="w-24 shrink-0 text-xs text-sub md:w-40 md:text-sm">{label}</dt>
      <dd className="min-w-0 flex-1 whitespace-pre-wrap break-words">{missing ? <span className="text-warning">入力もれ（空のまま）</span> : children}</dd>
    </div>
  );
}

const text = (value: unknown) => (str(value) === "" ? empty : str(value));

export default function FieldValue({ field, values, missing }: { field: FieldDef; values: Content; missing: Set<string> }) {
  const value = values[field.key];
  const isMissing = missing.has(field.key);
  switch (field.type) {
    case "text":
    case "textarea":
    case "select":
    case "advisor":
    case "date":
      return <Row label={field.label} missing={isMissing}>{text(value)}</Row>;
    case "datetime":
      return <Row label={field.label} missing={isMissing}>{str(value) ? showDateTime(value) : empty}</Row>;
    case "number":
      return <Row label={field.label} missing={isMissing}>{typeof value === "number" ? value.toLocaleString("ja-JP") : text(value)}</Row>;
    case "checkboxes":
      return <Row label={field.label} missing={isMissing}>{Array.isArray(value) && value.length ? value.join("、") : empty}</Row>;
    case "person":
      return (
        <>
          {(field.parts ?? []).map((part) => {
            const name = `${field.key}_${part}`;
            return <Row key={part} label={`${field.label}の${partLabel(part)}`} missing={missing.has(name)}>{text(values[name])}</Row>;
          })}
        </>
      );
    case "member_list":
    case "roster": {
      const rows = Array.isArray(value) ? (value as (MemberRow | null)[]) : [];
      const filled = rows.filter(Boolean) as MemberRow[];
      return (
        <Row label={field.label} missing={isMissing}>
          {filled.length === 0 ? empty : (
            <details>
              <summary className="cursor-pointer">{filled.length} 人</summary>
              <ul className="mt-1 text-sm">
                {rows.map((r, i) => (
                  <li key={i}>{r ? [r.role, r.position, r.student_id, r.name].filter(Boolean).join(" ") : <span className="text-sub">—</span>}</li>
                ))}
              </ul>
            </details>
          )}
        </Row>
      );
    }
    case "daily_schedule": {
      const count = dayCount(values[field.from ?? ""], values[field.to ?? ""]) ?? 0;
      const days = Array.from({ length: Math.min(Math.max(count, 0), field.max_days ?? 1) }, (_, i) => i + 1);
      if (days.length === 0) return <Row label={field.label}>{empty}</Row>;
      return (
        <>
          {days.map((d) => {
            const rows = Array.isArray(values[`${field.key}_day${d}`]) ? (values[`${field.key}_day${d}`] as { time?: string; plan?: string }[]) : [];
            return (
              <Row key={d} label={`${d}日目 ${dayDate(values[field.from ?? ""], d - 1).slice(5)}`}>
                {rows.length === 0 ? empty : rows.map((r, i) => <div key={i}>{[r.time, r.plan].filter(Boolean).join(" ")}</div>)}
              </Row>
            );
          })}
        </>
      );
    }
    case "money_table": {
      const items = Object.entries(field.items ?? {});
      const line = (prefix: string, title: string) => {
        const funding = values[`${prefix}_funding`];
        const parts = [yen(values[`${prefix}_amount`]), str(values[`${prefix}_detail`]), Array.isArray(funding) && funding.length ? `財源：${funding.join("・")}` : ""].filter(Boolean);
        return <Row key={prefix} label={title}>{parts.length ? parts.join(" ／ ") : empty}</Row>;
      };
      const total = moneyTotal(field, values);
      return (
        <>
          {items.map(([item, title]) => line(`${field.key}_${item}`, title))}
          {field.income && line(`${field.key}_income`, "収入")}
          <Row label="合計">{total === null ? empty : yen(total)}</Row>
        </>
      );
    }
    default:
      return null;
  }
}
