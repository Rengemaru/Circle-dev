// 書類の画面で共通に使う型と小さな部品。項目名は API と同じ snake_case（src/lib/api.ts の決まり）。
//
// 書類の記入内容（content）は「配置データの項目名 → 値」の平たい形（Backend の form_packages/*/sample.json と同じ）。
// 入力画面は、定義ファイル（GET /circles/:circle_id/document_kinds/:kind?version=）の sections から組み立てる。
// 部品（type）は13個（Notion「書類のまとまりの設計」§6-1）。部品ごとの値の形は src/components/documents/FieldInput.tsx。
import type { Paged, UserSummary } from "./types";

export type DocStatus = "draft" | "confirmed";
export type Content = Record<string, unknown>;

export type DocumentSummary = {
  id: string;
  circle_id: string;
  kind: string;
  kind_name: string | null;
  title: string;
  status: DocStatus;
  confirmed_at: string | null;
  event_id: string | null;
  created_by: UserSummary | null;
  created_at: string;
  updated_at: string;
};
export type DocumentList = { documents: DocumentSummary[] } & Paged;

// 入力もれ（missing）と、版の切り替えで増えた・なくなった欄の1件
export type FieldRef = { section: string; field: string; label: string };

export type TemplateChange = { from: string; to: string; note: string; added: FieldRef[]; removed: FieldRef[] };

export type ReadOnlyReason = "circle_suspended" | "confirmed" | "editing_by_other" | null;
export type DocPermissions = {
  edit: boolean;
  confirm: boolean;
  unconfirm: boolean;
  delete: boolean;
  revert: boolean;
  duplicate: boolean;
  pdf: boolean;
  read_only_reason: ReadOnlyReason;
};

// base_version … 控えを書き始めた版（まだ版がなければ 0）。outdated … その後にほかの人が保存して、控えの元の版が古い（そのままでは保存・確定できない）
export type AutosaveInfo = { author: UserSummary | null; at: string; mine: boolean; base_version: number; outdated: boolean };

export type DocumentDetail = DocumentSummary & {
  version: number; // 最後の版の番号（まだ版がなければ 0）。保存のときの base_version
  template_set: string; // 今使う定義ファイルの版（v3 など）
  template_change: TemplateChange | null;
  content: Content;
  content_source: "version" | "autosave" | "initial";
  autosave: AutosaveInfo | null;
  missing: FieldRef[];
  permissions: DocPermissions;
};

// ---- 定義ファイル ----

export type Condition = {
  field?: string;
  equals?: unknown;
  present?: boolean;
  more_than?: number;
  all?: Condition[];
  any?: Condition[];
};

export type FieldType =
  | "text" | "textarea" | "number" | "date" | "datetime" | "select" | "checkboxes"
  | "person" | "advisor" | "member_list" | "roster" | "daily_schedule" | "money_table";

export type FieldDef = {
  key: string;
  label: string;
  type: FieldType;
  required?: boolean;
  help?: string;
  default?: string;
  max_length?: number | Record<string, number>;
  min?: number;
  max?: number;
  options?: string[];
  parts?: string[];
  allow_free_text?: boolean;
  candidates?: string[];
  columns?: string[];
  source?: string;
  from?: string;
  to?: string;
  max_days?: number;
  max_rows?: number[];
  items?: Record<string, string>;
  funding?: string[];
  income?: boolean;
  max_amount?: number;
};

export type SectionDef = { title: string; when?: Condition; fields: FieldDef[] };
export type TemplateDef = { file: string; title?: string; when?: Condition; split?: { list: string; per_sheet: number } };

export type Definition = {
  id: string;
  version: number;
  name: string;
  description?: string;
  who_can_create: "admin" | "member";
  note?: string;
  event?: "new" | "confirmed";
  auto?: Record<string, string>;
  sections: SectionDef[];
  computed?: Record<string, { calc: string; of?: string; from?: string; to?: string }>;
  on_confirm?: string[];
  templates: TemplateDef[];
};

// event … 行事とのつながり。"new"（作ると行事が1つできる＝行事の申請）、"confirmed"（申請が確定した行事を選んで作る＝報告書）、null（関係ない）
export type DocumentKindSummary = {
  kind: string; name: string; description: string; version: string; who_can_create: "admin" | "member"; event: "new" | "confirmed" | null;
};
export type DocumentKindDetail = DocumentKindSummary & { latest_version: string; definition: Definition };

// ---- 版と違い ----

export type VersionSummary = {
  number: number;
  kind: "save" | "confirm";
  message: string | null;
  template_set: string;
  author_id: string | null;
  author_name: string | null;
  created_at: string;
};

export type DiffLine = { status: "same" | "added" | "removed"; text: string };
export type DiffField = { field: string; label: string; status: "same" | "changed" | "added" | "removed"; lines: DiffLine[] };
export type DiffResult = { from: VersionSummary | null; to: VersionSummary; changed: number; sections: { title: string; fields: DiffField[] }[] };

// ---- 行事と部員 ----

export type DocRef = { id: string; kind: string; status: DocStatus; confirmed_at: string | null };
export type EventItem = { id: string; name: string | null; start_at: string | null; end_at: string | null; application: DocRef | null; report: DocRef | null; reportable: boolean };
export type SelectableMember = { id: string; student_id: string | null; name: string | null };
export type MemberRow = { user_id?: string | null; student_id?: string | null; name?: string | null; role?: string | null; position?: string | null; phone?: string | null };

// ---- 小さな部品 ----

export const statusLabel: Record<DocStatus, string> = { draft: "作成中", confirmed: "確定" };
export const versionKindLabel: Record<VersionSummary["kind"], string> = { save: "保存", confirm: "確定" };

export const isBlank = (value: unknown) =>
  value === null || value === undefined || (typeof value === "string" && value.trim() === "") || (Array.isArray(value) && value.length === 0);

// 定義ファイルの when を内容に当てはめる（Backend の FormPdf::Condition と同じ決まり）
export function matches(condition: Condition | undefined, data: Content): boolean {
  if (!condition) return true;
  if (condition.all) return condition.all.every((c) => matches(c, data));
  if (condition.any) return condition.any.some((c) => matches(c, data));
  const value = data[condition.field ?? ""];
  if ("equals" in condition) return String(value ?? "") === String(condition.equals ?? "");
  if ("present" in condition) return !(value === null || value === undefined || value === "" || (Array.isArray(value) && value.length === 0)) === condition.present;
  if ("more_than" in condition) {
    const amount = Array.isArray(value) ? value.filter((v) => !isBlank(v)).length : Number(value) || 0;
    return amount > (condition.more_than ?? 0);
  }
  return true;
}

// セクションの場所の名前（入力画面の #s-1 など）。確認画面の「直しに行く」にも使う
export const sectionAnchor = (index: number) => `s-${index + 1}`;
export const sectionIndexByTitle = (definition: Definition, title: string) => definition.sections.findIndex((s) => s.title === title);

// 422 の details の項目名が、どの入力欄のものか（部品は <key>_◯◯ の項目を出す）
export const fieldOwns = (field: FieldDef, name: string) => name === field.key || name.startsWith(`${field.key}_`);

const PART_LABELS: Record<string, string> = { faculty: "学部", department: "学科", student_id: "学生番号", name: "氏名", phone: "電話番号" };
export const partLabel = (part: string) => PART_LABELS[part] ?? part;

// 入力もれ（Backend の Documents::Validator#missing と同じ決まり）。入力画面では、手元の値でその場で出す
export function missingOf(definition: Definition, data: Content): FieldRef[] {
  const result: FieldRef[] = [];
  for (const section of definition.sections) {
    if (!matches(section.when, data)) continue;
    for (const field of section.fields) {
      if (!field.required) continue;
      if (field.type === "person") {
        for (const part of field.parts ?? []) {
          const name = `${field.key}_${part}`;
          if (isBlank(data[name])) result.push({ section: section.title, field: name, label: `${field.label}（${partLabel(part)}）` });
        }
      } else if (isBlank(data[field.key])) {
        result.push({ section: section.title, field: field.key, label: field.label });
      }
    }
  }
  return result;
}

// 出てくる様式と枚数（split があれば人数で枚数を数える）
export function outputsOf(definition: Definition, data: Content) {
  return definition.templates
    .filter((t) => matches(t.when, data))
    .map((t) => {
      let sheets = 1;
      if (t.split) {
        const list = data[t.split.list];
        const count = Array.isArray(list) ? list.filter((v) => !isBlank(v)).length : 0;
        sheets = Math.max(1, Math.ceil(count / t.split.per_sheet));
      }
      return { title: t.title ?? t.file, sheets };
    });
}

// 自動で入る項目の出どころの名前（Backend の Documents::Diff::SOURCE_LABELS と同じ）
export const sourceLabel: Record<string, string> = {
  "circle.name": "団体名",
  "circle.short_name": "団体名（略称）",
  "circle.room_number": "部室番号",
  "circle.advisor": "顧問",
  "circle.president": "代表者（部長）",
  me: "作った人",
  today: "日付",
};

// 日時の欄の値（"2027-05-15T13:00" の形）を、datetime-local の入力欄に入る形にする
export const toLocalInput = (value: unknown, withTime: boolean) => {
  if (typeof value !== "string" || !value) return "";
  return withTime ? value.slice(0, 16) : value.slice(0, 10);
};

// 「2027-05-15T13:00」→「2027-05-15 13:00」
export const showDateTime = (value: unknown) => (typeof value === "string" ? value.replace("T", " ").slice(0, 16) : "");

const dateOnly = (value: unknown) => {
  if (typeof value !== "string" || !/^\d{4}-\d{2}-\d{2}/.test(value)) return null;
  const [y, m, d] = value.slice(0, 10).split("-").map(Number);
  return Date.UTC(y, m - 1, d);
};

// 行事の日数（開始の日と終了の日を両方数える）。分からなければ null、終了が開始より前なら -1
export function dayCount(from: unknown, to: unknown): number | null {
  const start = dateOnly(from);
  const end = dateOnly(to);
  if (start === null || end === null) return null;
  if (typeof from === "string" && typeof to === "string" && to < from) return -1;
  return Math.round((end - start) / 86400000) + 1;
}

export function dayDate(from: unknown, offset: number) {
  const start = dateOnly(from);
  if (start === null) return "";
  return new Date(start + offset * 86400000).toISOString().slice(0, 10);
}

export const yen = (value: unknown) => (typeof value === "number" ? `${value.toLocaleString("ja-JP")} 円` : "");

// お金の表の合計：(A)+(B)+(C)+(D)−(E)。金額が1つも入っていなければ null（Backend の Calculations.money_total と同じ）
export function moneyTotal(field: FieldDef, data: Content): number | null {
  const amounts = Object.keys(field.items ?? {}).map((item) => data[`${field.key}_${item}_amount`]);
  const income = field.income ? data[`${field.key}_income_amount`] : undefined;
  const all = [...amounts, income].filter((v) => v !== null && v !== undefined);
  if (all.length === 0 || !all.every((v) => typeof v === "number")) return null;
  return (amounts.filter((v): v is number => typeof v === "number").reduce((a, b) => a + b, 0)) - (typeof income === "number" ? income : 0);
}

export const pdfPath = (id: string, version?: number) => `/api/v1/documents/${id}/pdf${version ? `?version=${version}` : ""}`;
