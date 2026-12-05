// 2つの版の違い（GET /documents/:id/versions/:number/diff）。書類の内容を全部並べ、変わった行に色と ＋／− を付ける。
// onlyChanged を付けると、変わった項目だけを出す（保存がぶつかったとき）。
import type { DiffResult } from "@/lib/documents";

const lineStyle = { added: "bg-success-soft text-success", removed: "bg-danger-soft text-danger", same: "" } as const;
const mark = { added: "＋", removed: "−", same: "" } as const;

export function diffCounts(diff: DiffResult) {
  const lines = diff.sections.flatMap((s) => s.fields.flatMap((f) => f.lines));
  return { plus: lines.filter((l) => l.status === "added").length, minus: lines.filter((l) => l.status === "removed").length };
}

export default function DiffView({ diff, onlyChanged = false }: { diff: DiffResult; onlyChanged?: boolean }) {
  const sections = diff.sections
    .map((s) => ({ ...s, fields: onlyChanged ? s.fields.filter((f) => f.status !== "same") : s.fields }))
    .filter((s) => s.fields.length > 0);
  if (sections.length === 0) return <p className="text-sm text-sub">変わった所はありません。</p>;
  return (
    <div className="space-y-3">
      {sections.map((s) => (
        <div key={s.title}>
          <h3 className="py-1 font-medium">{s.title}</h3>
          {s.fields.map((f) => {
            const lines = f.lines.length ? f.lines : [{ status: "same" as const, text: "" }];
            return lines.map((l, i) => (
              <div key={`${f.field}-${i}`} className={`flex gap-2 rounded px-2 py-1 text-sm md:gap-3 md:px-3 ${lineStyle[l.status]}`}>
                <span className="w-4 shrink-0 font-medium">{mark[l.status]}</span>
                <span className={`w-24 shrink-0 text-xs leading-6 md:w-40 ${l.status === "same" ? "text-sub" : ""}`}>{i === 0 ? f.label : ""}</span>
                <span className="min-w-0 flex-1 whitespace-pre-wrap break-words">{l.text || <span className="text-sub">（空）</span>}</span>
              </div>
            ));
          })}
        </div>
      ))}
    </div>
  );
}
