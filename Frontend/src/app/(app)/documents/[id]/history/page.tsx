import { Suspense } from "react";
import { notFound } from "next/navigation";
import { Badge, Button, Card, MockNote, Note, PageHeader } from "@/components/ui";
import { getDocument, getDocuments, getVersions, isCircleAdmin } from "@/lib/mock";

const lineStyle: Record<string, string> = { "+": "bg-success-soft text-success", "-": "bg-danger-soft text-danger", " ": "" };
const mark: Record<string, string> = { "+": "＋", "-": "−", " ": "" };

// モックでは、書類の ID は JSON にあるものだけ。
export function generateStaticParams() {
  return getDocuments().map((d) => ({ id: d.id }));
}

async function Content({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  if (!getDocument(id)) notFound();
  const h = getVersions();
  const lines = h.diff.sections.flatMap((s) => s.lines);
  const plus = lines.filter((l) => l[0] === "+").length;
  const minus = lines.filter((l) => l[0] === "-").length;
  return (
    <>
      <MockNote />
      <PageHeader title="履歴" sub={`${h.title} ・ ${h.kind}`}>
        <Button variant="secondary" href={`/documents/${id}/edit`}>書類に戻る</Button>
      </PageHeader>
      <div className="grid gap-4 md:grid-cols-[360px_1fr] md:gap-6">
        <ol className="space-y-0.5 rounded-[10px] border border-line bg-surface p-1.5 md:self-start md:p-2">
          {h.versions.map((v) => (
            <li key={v.number} className={`rounded-lg px-3 py-2.5 ${v.number === h.diff.to ? "bg-primary-soft" : ""}`}>
              <div className="flex items-center gap-2">
                <span className="font-medium">版 {v.number}</span>
                <Badge tone={v.kind === "確定" ? "success" : "neutral"}>{v.kind}</Badge>
              </div>
              <div>{v.message}</div>
              <div className="text-xs text-sub">{v.at} ・ {v.author}</div>
            </li>
          ))}
        </ol>

        <Card title={`版 ${h.diff.from} → 版 ${h.diff.to} の違い`} action={isCircleAdmin() ? <Button variant="secondary">版 {h.diff.from} に戻す</Button> : undefined}>
          <div className="flex items-center gap-1.5">
            <Badge tone="success">＋ {plus} 行</Badge>
            <Badge tone="danger">− {minus} 行</Badge>
            <span className="flex-1" />
            <Badge tone="info">全部を表示</Badge>
            <Badge>変わった所だけ</Badge>
          </div>
          <Note>書類の内容を全部並べています。色の付いた行が、版 {h.diff.from} から変わった所です。</Note>
          {h.diff.sections.map((s) => (
            <div key={s.title}>
              <h3 className="py-1 font-medium">{s.title}</h3>
              {s.lines.map(([op, label, value], i) => (
                <div key={i} className={`flex gap-2 rounded px-2 py-1 md:gap-3 md:px-3 ${lineStyle[op]}`}>
                  <span className="w-4 shrink-0 font-medium">{mark[op]}</span>
                  <span className={`w-20 shrink-0 text-xs leading-6 md:w-40 ${op === " " ? "text-sub" : ""}`}>{label}</span>
                  <span className="flex-1">{value}</span>
                </div>
              ))}
            </div>
          ))}
          <Note>戻すボタンは、部長・副部長と全体の管理者にだけ出ます。戻すと、その内容で新しい版が 1 つ増えます。</Note>
        </Card>
      </div>
    </>
  );
}

// URL の ID は表示のときにしか分からないので、中身だけ Suspense で包む（ナビは先に出る）。
export default function Page({ params }: { params: Promise<{ id: string }> }) {
  return (
    <Suspense fallback={<p className="text-sub">読み込み中…</p>}>
      <Content params={params} />
    </Suspense>
  );
}
