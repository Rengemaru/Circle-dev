"use client";

// 定義ファイルの入力欄1つぶん（部品13個。Notion「書類のまとまりの設計」§6-1）。
//
// 部品ごとの値の形（記入内容の項目名 → 値）：
//   text・textarea・advisor … <key>: 文字
//   number                  … <key>: 整数（空は null）
//   date / datetime         … <key>: "2027-05-15" / "2027-05-15T13:00"
//   select                  … <key>: 選んだ文字
//   checkboxes              … <key>: 選んだ文字の並び
//   person                  … <key>_<part>: 文字（part は faculty・department・student_id・name・phone のうち parts に書いた分）
//   member_list・roster     … <key>: [{ user_id, student_id, name, … }]（roster は自動で並び、直さない）
//   daily_schedule          … <key>_day<N>: [{ time, plan }]（N 日目の日付 <key>_day<N>_date はサーバーが入れる）
//   money_table             … <key>_<費目>_amount / _detail / _funding、<key>_income_amount / _detail（合計 <key>_total はサーバーが入れる）
//
// 上限（max_length・max・max_rows）は入力画面で止める（TASK_05 の決定）。超えた値がサーバーで 422 になったときは、errors に理由が来る。
import { useMemo, useState, type ReactNode } from "react";
import { detailMessage, query, type ApiErrorDetail } from "@/lib/api";
import {
  dayCount, dayDate, moneyTotal, partLabel, toLocalInput, yen,
  type Content, type FieldDef, type MemberRow, type SelectableMember,
} from "@/lib/documents";
import type { Advisor } from "@/lib/types";
import { useApi } from "@/lib/useApi";
import { Badge } from "../ui";

type SetValue = (name: string, value: unknown) => void;
export type FieldProps = {
  field: FieldDef;
  values: Content;
  setValue: SetValue;
  errors: ApiErrorDetail[];
  readOnly: boolean;
  missing: Set<string>; // 入力もれの項目名
  circleId: string;
};

const inputBase = "min-h-11 w-full rounded-md border px-3 py-2 text-sm md:min-h-0 disabled:bg-bg disabled:text-sub";
const inputClass = (bad: boolean) => `${inputBase} ${bad ? "border-danger" : "border-line"} bg-surface`;
const str = (value: unknown) => (value === null || value === undefined ? "" : String(value));
const limitOf = (field: FieldDef, name?: string) => (typeof field.max_length === "number" ? field.max_length : name && field.max_length ? field.max_length[name] : undefined);

function Messages({ errors }: { errors: ApiErrorDetail[] }) {
  if (errors.length === 0) return null;
  return (
    <ul role="alert" className="mt-1 space-y-0.5 text-xs text-danger">
      {errors.map((e, i) => <li key={`${e.field}-${e.code}-${i}`}>{detailMessage(e)}</li>)}
    </ul>
  );
}

function Counter({ value, limit }: { value: string; limit?: number }) {
  if (!limit) return null;
  return <span className={`text-xs ${value.length >= limit ? "text-warning" : "text-sub"}`}>{value.length} / {limit} 字</span>;
}

function MissingMark() {
  return <span className="ml-2 text-xs text-warning">● 入力もれ</span>;
}

// 欄の名前・説明・理由の枠
function Frame({ label, help, missing, errors, children, extra, as = "label" }: { label: ReactNode; help?: string; missing?: boolean; errors: ApiErrorDetail[]; children: ReactNode; extra?: ReactNode; as?: "label" | "fieldset" }) {
  const head = (
    <span className="mb-1.5 flex flex-wrap items-center justify-between gap-x-3 text-xs text-sub">
      <span>{label}{missing && <MissingMark />}</span>
      {extra}
    </span>
  );
  const body = (
    <>
      {children}
      {help && <span className="mt-1 block text-xs text-sub">{help}</span>}
      <Messages errors={errors} />
    </>
  );
  if (as === "fieldset") return <fieldset className="block min-w-0"><legend className="contents">{head}</legend>{body}</fieldset>;
  return <label className="block min-w-0">{head}{body}</label>;
}

export default function FieldInput(props: FieldProps) {
  switch (props.field.type) {
    case "text": return <TextInput {...props} />;
    case "textarea": return <TextInput {...props} multiline />;
    case "number": return <NumberInput {...props} />;
    case "date": return <DateInput {...props} />;
    case "datetime": return <DateInput {...props} withTime />;
    case "select": return <SelectInput {...props} />;
    case "checkboxes": return <CheckboxesInput {...props} />;
    case "person": return <PersonInput {...props} />;
    case "advisor": return <AdvisorInput {...props} />;
    case "member_list": return <MemberListInput {...props} />;
    case "roster": return <RosterView {...props} />;
    case "daily_schedule": return <ScheduleInput {...props} />;
    case "money_table": return <MoneyInput {...props} />;
    default: return <p className="text-sm text-danger">知らない部品です：{String((props.field as FieldDef).type)}</p>;
  }
}

function TextInput({ field, values, setValue, errors, readOnly, missing, multiline }: FieldProps & { multiline?: boolean }) {
  const value = str(values[field.key]);
  const limit = limitOf(field);
  const bad = errors.length > 0;
  return (
    <Frame label={field.label} help={field.help} missing={missing.has(field.key)} errors={errors} extra={!readOnly && <Counter value={value} limit={limit} />}>
      {multiline ? (
        <textarea value={value} maxLength={limit} disabled={readOnly} rows={Math.min(8, Math.max(3, Math.ceil((limit ?? 100) / 60)))} aria-invalid={bad || undefined}
          onChange={(e) => setValue(field.key, e.target.value)} className={inputClass(bad)} />
      ) : (
        <input value={value} maxLength={limit} disabled={readOnly} aria-invalid={bad || undefined} onChange={(e) => setValue(field.key, e.target.value)} className={inputClass(bad)} />
      )}
    </Frame>
  );
}

// 数字の欄。打ちかけの文字（「-」など）を残せるよう、画面では文字で持ち、整数に読めたら整数で値にする
function NumberBox({ value, onChange, min, max, disabled, bad, label }: { value: unknown; onChange: (v: number | string | null) => void; min?: number; max?: number; disabled: boolean; bad: boolean; label?: string }) {
  return (
    <input type="number" inputMode="numeric" step={1} min={min} max={max} value={str(value)} disabled={disabled} aria-label={label} aria-invalid={bad || undefined}
      onChange={(e) => {
        const text = e.target.value;
        if (text === "") return onChange(null);
        const n = Number(text);
        onChange(Number.isInteger(n) ? n : text);
      }}
      className={`${inputClass(bad)} text-right`} />
  );
}

function NumberInput({ field, values, setValue, errors, readOnly, missing }: FieldProps) {
  const hint = field.max !== undefined ? `${(field.min ?? 0).toLocaleString("ja-JP")}〜${field.max.toLocaleString("ja-JP")}` : undefined;
  return (
    <Frame label={field.label} help={field.help} missing={missing.has(field.key)} errors={errors} extra={!readOnly && hint && <span className="text-xs text-sub">{hint}</span>}>
      <NumberBox value={values[field.key]} onChange={(v) => setValue(field.key, v)} min={field.min} max={field.max} disabled={readOnly} bad={errors.length > 0} />
    </Frame>
  );
}

function DateInput({ field, values, setValue, errors, readOnly, missing, withTime }: FieldProps & { withTime?: boolean }) {
  return (
    <Frame label={field.label} help={field.help} missing={missing.has(field.key)} errors={errors}>
      <input type={withTime ? "datetime-local" : "date"} value={toLocalInput(values[field.key], !!withTime)} disabled={readOnly} aria-invalid={errors.length > 0 || undefined}
        onChange={(e) => setValue(field.key, e.target.value || null)} className={`${inputClass(errors.length > 0)} md:max-w-[260px]`} />
    </Frame>
  );
}

function SelectInput({ field, values, setValue, errors, readOnly, missing }: FieldProps) {
  const value = str(values[field.key]);
  return (
    <Frame as="fieldset" label={field.label} help={field.help} missing={missing.has(field.key)} errors={errors}>
      <div className="flex flex-wrap gap-x-5">
        {(field.options ?? []).map((o) => (
          <label key={o} className="flex min-h-11 items-center gap-1.5 md:min-h-8">
            <input type="radio" name={field.key} checked={value === o} disabled={readOnly} onChange={() => setValue(field.key, o)} className="size-4 accent-primary" />
            {o}
          </label>
        ))}
      </div>
    </Frame>
  );
}

function Checks({ name, options, value, onChange, disabled }: { name: string; options: string[]; value: unknown; onChange: (v: string[]) => void; disabled: boolean }) {
  const selected = Array.isArray(value) ? value.map(String) : [];
  return (
    <div className="flex flex-wrap gap-x-5">
      {options.map((o) => (
        <label key={o} className="flex min-h-11 items-center gap-1.5 md:min-h-8">
          <input type="checkbox" name={name} checked={selected.includes(o)} disabled={disabled} className="size-4 accent-primary"
            onChange={(e) => onChange(e.target.checked ? options.filter((x) => x === o || selected.includes(x)) : selected.filter((x) => x !== o))} />
          {o}
        </label>
      ))}
    </div>
  );
}

function CheckboxesInput({ field, values, setValue, errors, readOnly, missing }: FieldProps) {
  return (
    <Frame as="fieldset" label={field.label} help={field.help} missing={missing.has(field.key)} errors={errors}>
      <Checks name={field.key} options={field.options ?? []} value={values[field.key]} onChange={(v) => setValue(field.key, v)} disabled={readOnly} />
    </Frame>
  );
}

function useSelectable(circleId: string, sources: string[] | undefined) {
  const names = (sources ?? ["circle.members"]).join(",");
  return useApi<{ members: SelectableMember[] }>(`/circles/${circleId}/members/selectable${query({ sources: names === "circle.members" ? undefined : names })}`);
}

// 部員から1人選ぶ。選ぶと学生番号と氏名が入る。学部・学科・電話番号は手で直せる（API が部員の学部や電話番号を返さないため、選び直したら書き直す）
// 部員を選び直すと、サーバーがその人の登録の値で入れ直す部品（API の Documents::Content と同じ。返事の content で画面に入る）
const REFILLED_PARTS = ["faculty", "department", "phone"];

function PersonInput({ field, values, setValue, errors, readOnly, missing, circleId }: FieldProps) {
  const { data } = useSelectable(circleId, undefined);
  const parts = field.parts ?? [];
  const sid = str(values[`${field.key}_student_id`]);
  const members = data?.members ?? [];
  const known = members.some((m) => m.student_id === sid);
  const choose = (studentId: string) => {
    const m = members.find((x) => x.student_id === studentId);
    if (parts.includes("student_id")) setValue(`${field.key}_student_id`, m?.student_id ?? null);
    if (parts.includes("name")) setValue(`${field.key}_name`, m?.name ?? null);
    for (const part of parts) if (!["student_id", "name"].includes(part)) setValue(`${field.key}_${part}`, null);
  };
  const owned = (part: string) => errors.filter((e) => e.field === `${field.key}_${part}`);
  const others = errors.filter((e) => !parts.some((p) => e.field === `${field.key}_${p}`));
  const editable = parts.filter((p) => !["student_id", "name"].includes(p));
  const refilled = editable.filter((p) => REFILLED_PARTS.includes(p));
  const manual = editable.filter((p) => !REFILLED_PARTS.includes(p));
  return (
    <div className="space-y-3">
      <Frame label={`${field.label}（部員から選ぶ）`} help={field.help} missing={missing.has(`${field.key}_student_id`) || missing.has(`${field.key}_name`)} errors={[...owned("student_id"), ...owned("name")]}>
        <select value={sid} disabled={readOnly} onChange={(e) => choose(e.target.value)} className={`${inputClass(owned("student_id").length > 0)} md:max-w-[360px]`}>
          <option value="">選んでください</option>
          {!known && sid && <option value={sid}>{sid} {str(values[`${field.key}_name`])}（今の部員の一覧にいません）</option>}
          {members.map((m) => <option key={m.id} value={m.student_id ?? ""}>{m.student_id} {m.name}</option>)}
        </select>
      </Frame>
      {editable.length > 0 && (
        <div className="grid gap-3 md:grid-cols-3">
          {editable.map((part) => {
            const name = `${field.key}_${part}`;
            return (
              <Frame key={part} label={`${field.label}の${partLabel(part)}`} missing={missing.has(name)} errors={owned(part)}>
                <input value={str(values[name])} disabled={readOnly} inputMode={part === "phone" ? "tel" : undefined} aria-invalid={owned(part).length > 0 || undefined}
                  onChange={(e) => setValue(name, e.target.value)} className={inputClass(owned(part).length > 0)} />
              </Frame>
            );
          })}
        </div>
      )}
      {!readOnly && refilled.length > 0 && (
        <p className="text-xs text-sub">選び直すと、自動保存のときに{refilled.map(partLabel).join("・")}をその人の登録の値で入れ直します。違うときは、ここで直してください。</p>
      )}
      {!readOnly && manual.length > 0 && <p className="text-xs text-sub">選び直したときは、{manual.map(partLabel).join("・")}を書き直してください。</p>}
      <Messages errors={others} />
    </div>
  );
}

// 顧問から選ぶ。手入力もでき（allow_free_text）、そのとき警告を出す
function AdvisorInput({ field, values, setValue, errors, readOnly, missing, circleId }: FieldProps) {
  const { data } = useApi<{ advisors: Advisor[] }>(`/circles/${circleId}/advisors`);
  const value = str(values[field.key]);
  const advisors = data?.advisors ?? [];
  const isAdvisor = advisors.some((a) => a.name === value);
  const [free, setFree] = useState<boolean | null>(null);
  const freeMode = free ?? (value !== "" && data !== undefined && !isAdvisor);
  const limit = limitOf(field);
  const bad = errors.length > 0;
  return (
    <Frame as="fieldset" label={field.label} help={field.help} missing={missing.has(field.key)} errors={errors} extra={!readOnly && freeMode && <Counter value={value} limit={limit} />}>
      <div className="space-y-2">
        <select value={freeMode ? "__free" : value} disabled={readOnly} aria-label={`${field.label}を選ぶ`} className={`${inputClass(bad)} md:max-w-[360px]`}
          onChange={(e) => {
            if (e.target.value === "__free") { setFree(true); return; }
            setFree(false);
            setValue(field.key, e.target.value || null);
          }}>
          <option value="">選んでください</option>
          {advisors.map((a) => <option key={a.id} value={a.name}>{a.name}{a.title ? `（${a.title}）` : ""}</option>)}
          {field.allow_free_text && <option value="__free">顧問以外を手で書く</option>}
        </select>
        {freeMode && (
          <>
            <input value={value} maxLength={limit} disabled={readOnly} aria-label={`${field.label}（手で書く）`} aria-invalid={bad || undefined}
              onChange={(e) => setValue(field.key, e.target.value)} className={inputClass(bad)} />
            <p className="rounded-md bg-warning-soft px-3 py-2 text-xs">顧問の一覧にない人です。顧問の先生以外を書くと、大学から差し戻されることがあります。</p>
          </>
        )}
      </div>
    </Frame>
  );
}

// 部員から何人か選ぶ。候補（candidates）は API の members/selectable から。今の値にいて候補にいない人も、外せるように並べる
function MemberListInput({ field, values, setValue, errors, readOnly, missing, circleId }: FieldProps) {
  const { data, error } = useSelectable(circleId, field.candidates);
  const [filter, setFilter] = useState("");
  const rows = useMemo(() => (Array.isArray(values[field.key]) ? (values[field.key] as MemberRow[]) : []), [values, field.key]);
  const selected = new Set(rows.map((r) => r.user_id ?? `s:${r.student_id}`));
  const candidates = useMemo(() => {
    const list: MemberRow[] = (data?.members ?? []).map((m) => ({ user_id: m.id, student_id: m.student_id, name: m.name }));
    const ids = new Set(list.map((m) => m.user_id));
    for (const r of rows) if (!r.user_id || !ids.has(r.user_id)) list.push(r);
    return list.sort((a, b) => str(a.student_id).localeCompare(str(b.student_id)));
  }, [data, rows]);
  const key = (r: MemberRow) => r.user_id ?? `s:${r.student_id}`;
  const toggle = (r: MemberRow, on: boolean) => {
    const next = on ? [...rows, { user_id: r.user_id, student_id: r.student_id, name: r.name }] : rows.filter((x) => key(x) !== key(r));
    setValue(field.key, next);
  };
  const shown = filter ? candidates.filter((r) => `${str(r.student_id)} ${str(r.name)}`.includes(filter.trim())) : candidates;
  const unknown = (r: MemberRow) => !r.user_id;
  return (
    <Frame as="fieldset" label={field.label} help={field.help} missing={missing.has(field.key)} errors={errors}
      extra={<Badge tone="info">{candidates.length}人中 {rows.length}人を選択</Badge>}>
      {error && <p className="text-xs text-danger">部員の一覧を読めませんでした：{error.message}</p>}
      {!readOnly && candidates.length > 8 && (
        <input type="search" value={filter} onChange={(e) => setFilter(e.target.value)} placeholder="学生番号・氏名で絞る" aria-label={`${field.label}を絞る`} className={`${inputClass(false)} mb-2 md:max-w-[280px]`} />
      )}
      {candidates.length === 0 ? (
        <p className="rounded-lg border border-line px-3.5 py-3 text-sub">選べる部員がいません。</p>
      ) : (
        <ul className="max-h-[420px] overflow-y-auto rounded-lg border border-line">
          {shown.map((r) => (
            <li key={key(r)} className="border-b border-line last:border-b-0">
              <label className="flex items-center gap-3 px-3.5 py-3 md:py-2">
                <input type="checkbox" checked={selected.has(key(r))} disabled={readOnly} onChange={(e) => toggle(r, e.target.checked)} className="size-[18px] accent-primary" />
                <span className="w-24 text-sub">{r.student_id}</span>
                <span className="flex-1">{r.name}</span>
                {unknown(r) && <Badge tone="danger">選べる部員ではありません</Badge>}
              </label>
            </li>
          ))}
        </ul>
      )}
    </Frame>
  );
}

const columnLabel: Record<string, string> = { role: "役職", position: "役名", student_id: "学生番号", name: "氏名", phone: "電話番号" };

// 自動で並ぶ一覧（直さない）。保存・確定のたびに、その時点の値で並べ直される
function RosterView({ field, values }: FieldProps) {
  const rows = Array.isArray(values[field.key]) ? (values[field.key] as (MemberRow | null)[]) : [];
  const columns = field.columns ?? ["student_id", "name"];
  return (
    <div>
      <span className="mb-1.5 block text-xs text-sub">{field.label}（自動で並びます。直せません）</span>
      {rows.length === 0 ? (
        <p className="rounded-lg bg-bg px-3.5 py-3 text-sub">まだ誰もいません。</p>
      ) : (
        <div className="overflow-x-auto rounded-lg bg-bg">
          <table className="w-full text-sm">
            <thead><tr className="text-left text-xs text-sub">{columns.map((c) => <th key={c} className="px-3 py-2 font-normal">{columnLabel[c] ?? c}</th>)}</tr></thead>
            <tbody>
              {rows.map((r, i) => (
                <tr key={i} className="border-t border-line">
                  {columns.map((c) => <td key={c} className="px-3 py-2">{r ? str((r as Record<string, unknown>)[c]) : <span className="text-sub">—</span>}</td>)}
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      )}
      {field.help && <span className="mt-1 block text-xs text-sub">{field.help}</span>}
    </div>
  );
}

type ScheduleRow = { time?: string | null; plan?: string | null };

// 日ごとの「時刻と予定」の行。日数は開始・終了から決まる（max_days まで）。行数は紙の行数（max_rows）まで
function ScheduleInput({ field, values, setValue, errors, readOnly }: FieldProps) {
  const maxDays = field.max_days ?? 1;
  const count = dayCount(values[field.from ?? ""], values[field.to ?? ""]);
  const days = count === null ? (values[field.from ?? ""] ? 1 : 0) : count;
  const timeLimit = limitOf(field, "time");
  const planLimit = limitOf(field, "plan");
  // 日程の外になった日に行が残っていれば、それも出して消せるようにする
  const shownDays = Array.from({ length: maxDays }, (_, i) => i + 1).filter((d) => d <= Math.max(days, 0) || (Array.isArray(values[`${field.key}_day${d}`]) && (values[`${field.key}_day${d}`] as unknown[]).length > 0));
  // 開始が空のうち（複製の直後など）は日数が分からないので、日程の外とは言わない（API と同じ。開発者の決定・2026-12-06 TASK_23）
  const hasStart = !!values[field.from ?? ""];
  return (
    <fieldset className="space-y-4">
      <legend className="mb-1.5 text-xs text-sub">{field.label}</legend>
      {days === 0 && <p className="rounded-lg bg-bg px-3.5 py-3 text-sub">{shownDays.length > 0 ? "開始日時を入れると、日ごとの日付が入ります。" : "開始日時を入れると、日ごとの行が出ます。"}</p>}
      {days === -1 && <p className="text-xs text-danger">終了は、開始より後にしてください。</p>}
      {days > maxDays && <p className="text-xs text-danger">行動予定は {maxDays} 日までです（今は {days} 日）。</p>}
      {shownDays.map((d) => {
        const name = `${field.key}_day${d}`;
        const rows = Array.isArray(values[name]) ? (values[name] as ScheduleRow[]) : [];
        const maxRows = field.max_rows?.[d - 1];
        const outside = hasStart && d > Math.max(days, 1);
        const dayErrors = errors.filter((e) => e.field === name);
        const update = (next: ScheduleRow[]) => setValue(name, next);
        return (
          <div key={d} className="space-y-2">
            <div className="flex flex-wrap items-center justify-between gap-2 text-sm">
              <span className="font-medium">{d}日目 <span className="font-normal text-sub">{outside ? "" : dayDate(values[field.from ?? ""], d - 1)}</span></span>
              {maxRows && <span className="text-xs text-sub">{rows.length} / {maxRows} 行</span>}
            </div>
            {outside && <p className="text-xs text-danger">行事の日程の外です。この日の行を消してください。</p>}
            {rows.length === 0 && !outside && <p className="text-xs text-sub">まだ予定がありません。</p>}
            <ul className="space-y-2">
              {rows.map((r, i) => (
                <li key={i} className="grid grid-cols-[5.5rem_1fr_auto] items-start gap-2">
                  <input value={str(r.time)} maxLength={timeLimit} disabled={readOnly} placeholder="9:00" aria-label={`${d}日目の${i + 1}行目の時刻`}
                    onChange={(e) => update(rows.map((x, j) => (j === i ? { ...x, time: e.target.value } : x)))} className={inputClass(false)} />
                  <input value={str(r.plan)} maxLength={planLimit} disabled={readOnly} placeholder="予定" aria-label={`${d}日目の${i + 1}行目の予定`}
                    onChange={(e) => update(rows.map((x, j) => (j === i ? { ...x, plan: e.target.value } : x)))} className={inputClass(false)} />
                  {!readOnly && (
                    <button type="button" aria-label={`${d}日目の${i + 1}行目を消す`} onClick={() => update(rows.filter((_, j) => j !== i))} className="min-h-11 px-2 text-sub md:min-h-9">×</button>
                  )}
                </li>
              ))}
            </ul>
            {!readOnly && !outside && (!maxRows || rows.length < maxRows) && (
              <button type="button" className="min-h-11 text-sm text-primary md:min-h-0" onClick={() => update([...rows, { time: "", plan: "" }])}>＋ 行を足す</button>
            )}
            <Messages errors={dayErrors} />
          </div>
        );
      })}
      {timeLimit && planLimit && !readOnly && <p className="text-xs text-sub">時刻は {timeLimit} 字、予定は {planLimit} 字までです。</p>}
      <Messages errors={errors.filter((e) => !shownDays.some((d) => e.field === `${field.key}_day${d}`))} />
    </fieldset>
  );
}

// 費目ごとの金額・内訳・財源と収入。合計 (A)+(B)+(C)+(D)−(E) も出す
function MoneyInput({ field, values, setValue, errors, readOnly }: FieldProps) {
  const items = Object.entries(field.items ?? {});
  const detailLimit = limitOf(field, "detail");
  const incomeLimit = limitOf(field, "income_detail");
  const total = moneyTotal(field, values);
  const own = (name: string) => errors.filter((e) => e.field === name);
  const letters = "ABCDEFGH";
  const row = (prefix: string, title: string, limit: number | undefined, withFunding: boolean) => {
    const amount = `${prefix}_amount`;
    const detail = `${prefix}_detail`;
    const funding = `${prefix}_funding`;
    const rowErrors = [...own(amount), ...own(detail), ...own(funding)];
    return (
      <div key={prefix} className="space-y-2 border-b border-line pb-3 last:border-b-0">
        <div className="grid gap-2 md:grid-cols-[10rem_12rem_1fr] md:items-start">
          <span className="pt-2 text-sm font-medium">{title}</span>
          <label className="block">
            <span className="sr-only">{title}の金額（円）</span>
            <div className="flex items-center gap-1.5">
              <NumberBox value={values[amount]} onChange={(v) => setValue(amount, v)} min={0} max={field.max_amount} disabled={readOnly} bad={own(amount).length > 0} label={`${title}の金額`} />
              <span className="text-sm text-sub">円</span>
            </div>
          </label>
          <label className="block">
            <span className="mb-1 flex justify-between text-xs text-sub"><span>内訳</span>{!readOnly && <Counter value={str(values[detail])} limit={limit} />}</span>
            <textarea value={str(values[detail])} maxLength={limit} disabled={readOnly} rows={2} onChange={(e) => setValue(detail, e.target.value)} className={inputClass(own(detail).length > 0)} />
          </label>
        </div>
        {withFunding && field.funding && (
          <div className="md:pl-[10.5rem]">
            <span className="mb-1 block text-xs text-sub">財源</span>
            <Checks name={funding} options={field.funding} value={values[funding]} onChange={(v) => setValue(funding, v)} disabled={readOnly} />
          </div>
        )}
        <Messages errors={rowErrors} />
      </div>
    );
  };
  return (
    <fieldset className="space-y-3">
      <legend className="mb-1.5 text-xs text-sub">{field.label}{field.max_amount ? `（金額は ${field.max_amount.toLocaleString("ja-JP")} 円まで）` : ""}</legend>
      {field.help && <p className="text-xs text-sub">{field.help}</p>}
      {items.map(([item, title], i) => row(`${field.key}_${item}`, `(${letters[i]}) ${title}`, detailLimit, true))}
      {field.income && row(`${field.key}_income`, `(${letters[items.length]}) 収入`, incomeLimit, false)}
      <div className="flex items-center justify-between rounded-lg bg-bg px-3.5 py-2.5">
        <span className="text-sm">合計（{items.map((_, i) => letters[i]).join("+")}{field.income ? `−${letters[items.length]}` : ""}）</span>
        <span className="font-medium">{total === null ? "—" : yen(total)}</span>
      </div>
    </fieldset>
  );
}
