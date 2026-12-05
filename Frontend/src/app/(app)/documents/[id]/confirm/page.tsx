import { Suspense } from "react";
import { notFound } from "next/navigation";
import { CircleButton } from "@/components/CircleLinks";
import ConfirmButton from "@/components/ConfirmButton";
import { Badge, Button, Callout, Card, MockNote, Note, PageHeader } from "@/components/ui";
import { canManageDocuments, getDocument, getDocuments, getEventApplication, getMissingSections, sectionAnchor } from "@/lib/mock";

// 提出はシステムの外。確定の後に、紙で出すことだけを伝える。
const howToSubmit = "PDF を印刷して、学生課に出してください。提出はこのシステムでは記録しません。";

// モックでは、書類の ID は JSON にあるものだけ。
export function generateStaticParams() {
  return getDocuments().map((d) => ({ id: d.id }));
}

async function Content({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const doc = getDocument(id);
  if (!doc) notFound();
  const form = getEventApplication();
  const confirmed = doc.status === "confirmed";
  const missing = getMissingSections();
  const edit = (title: string) => `/documents/${id}/edit#${sectionAnchor(title)}`;
  const back = confirmed ? <CircleButton sub="/documents" variant="secondary" full>書類の一覧に戻る</CircleButton> : <Button variant="secondary" href={`/documents/${id}/edit`} full>入力に戻る</Button>;
  return (
    <>
      <MockNote />
      <PageHeader title="確認して確定" sub={`${doc.title} ・ ${doc.kind}`}>
        <span className="hidden md:block">{back}</span>
      </PageHeader>
      <div className="grid gap-4 md:grid-cols-[1fr_340px] md:gap-6">
        <div className="space-y-4">
          {form.missing.length > 0 && (
            <Callout>
              <p>入力もれが {form.missing.length} つあります。{confirmed ? "" : "空のままでも確定できます。"}</p>
              <ul>
                {form.missing.map((m) => (
                  <li key={m.label} className="flex flex-wrap items-center gap-x-3">
                    <span>{m.section}：{m.label}</span>
                    {!confirmed && <Button variant="link" href={edit(m.section)}>直しに行く</Button>}
                  </li>
                ))}
              </ul>
            </Callout>
          )}
          {form.summary.map((s) => (
            <Card
              key={s.title}
              title={<span className="flex items-center gap-2">{s.title}{missing.includes(s.title) && <Badge tone="warning">入力もれ</Badge>}</span>}
              action={confirmed ? undefined : <Button variant="link" href={edit(s.title)}>編集</Button>}
            >
              <dl className="space-y-2">
                {s.rows.map(([k, v]) => (
                  <div key={k} className="flex gap-3 md:gap-4">
                    <dt className="w-24 shrink-0 text-xs text-sub md:w-36 md:text-sm">{k}</dt>
                    <dd className="flex-1">{v || <span className="text-warning">入力もれ（空のまま）</span>}</dd>
                  </div>
                ))}
              </dl>
            </Card>
          ))}
        </div>
        <div className="space-y-3 md:self-start">
          <Card title={<span className="flex items-center gap-2">出てくる PDF{confirmed && <Badge tone="success">確定ずみ</Badge>}</span>}>
            {form.outputs.map((o) => (
              <div key={o.name} className="flex justify-between">
                <span>{o.name}</span>
                <span className="text-xs text-sub">{o.pages} 枚</span>
              </div>
            ))}
            <Button full>{confirmed ? "PDF を出す" : "確定して PDF を出す"}</Button>
            {confirmed ? (
              <>
                <Callout tone="primary">{howToSubmit}</Callout>
                <Note>確定ずみの書類は、確定を取り消してから直します。取り消すまで保存できません。</Note>
              </>
            ) : (
              <>
                <Note>{howToSubmit}</Note>
                <Note>確定すると、取り消すまで直せなくなります。直すときは部長・副部長が確定を取り消します。</Note>
              </>
            )}
            {canManageDocuments() && (
              <div className="space-y-2 border-t border-line pt-3">
                <Note>部長・副部長・全体の管理者の操作</Note>
                <div className="flex flex-wrap gap-2">
                  {confirmed && (
                    <ConfirmButton label="確定を取り消す" variant="secondary" title="確定を取り消しますか" confirmLabel="確定を取り消す">
                      <p>「{doc.title}」（{doc.kind}）の確定を取り消します。</p>
                      <p>同じ内容で保存の版が 1 つ増え、また直せるようになります。</p>
                      <Note>取り消したことは操作の記録に残ります。</Note>
                    </ConfirmButton>
                  )}
                  <ConfirmButton label="書類を消す" variant="danger" title="書類を消しますか" confirmLabel="書類を消す" confirmVariant="danger">
                    <p>「{doc.title}」（{doc.kind}）を、履歴ごと消します。</p>
                    <p>消すと元に戻せません。</p>
                    <Note>消したことは操作の記録に残ります。</Note>
                  </ConfirmButton>
                </div>
              </div>
            )}
          </Card>
          <div className="md:hidden">{back}</div>
        </div>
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
