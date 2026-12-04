import { Suspense } from "react";
import { Button, Callout, Card, Note, PageHeader } from "@/components/ui";
import { getDocument, getDocuments, getEventApplication } from "@/lib/mock";

// モックでは、書類の ID は JSON にあるものだけ。
export function generateStaticParams() {
  return getDocuments().map((d) => ({ id: d.id }));
}

async function Content({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const doc = getDocument(id);
  const form = getEventApplication();
  return (
    <>
      <PageHeader title="確認して確定" sub={`${doc.title} ・ ${doc.kind}`}>
        <span className="hidden md:block"><Button variant="secondary" href={`/documents/${id}/edit`}>入力に戻る</Button></span>
      </PageHeader>
      <div className="grid gap-4 md:grid-cols-[1fr_340px] md:gap-6">
        <div className="space-y-4">
          {form.missing.length > 0 && <Callout>入力もれが {form.missing.length} つあります：{form.missing.join("、")}。空のままでも確定できます。</Callout>}
          {form.summary.map((s) => (
            <Card key={s.title} title={s.title} action={<Button variant="link" href={`/documents/${id}/edit`}>編集</Button>}>
              <dl className="space-y-2">
                {s.rows.map(([k, v]) => (
                  <div key={k} className="flex gap-3 md:gap-4">
                    <dt className="w-24 shrink-0 text-xs text-sub md:w-36 md:text-sm">{k}</dt>
                    <dd className="flex-1">{v}</dd>
                  </div>
                ))}
              </dl>
            </Card>
          ))}
        </div>
        <div className="space-y-3 md:self-start">
          <Card title="出てくる PDF">
            {form.outputs.map((o) => (
              <div key={o.name} className="flex justify-between">
                <span>{o.name}</span>
                <span className="text-xs text-sub">{o.pages} 枚</span>
              </div>
            ))}
            <Button full>確定して PDF を出す</Button>
            <Note>確定したあとも直せます。直して保存すると新しい版になり、履歴に残ります。</Note>
          </Card>
          <div className="md:hidden"><Button variant="secondary" href={`/documents/${id}/edit`} full>入力に戻る</Button></div>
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
