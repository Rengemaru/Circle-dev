import { Suspense } from "react";
import { Badge, Button, Card, Field, Note, PageHeader, RadioGroup } from "@/components/ui";
import { getDocument, getDocuments, getEventApplication, getMembers } from "@/lib/mock";

// モックでは、書類の ID は JSON にあるものだけ。
export function generateStaticParams() {
  return getDocuments().map((d) => ({ id: d.id }));
}

async function Content({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params;
  const doc = getDocument(id);
  const form = getEventApplication();
  const members = getMembers();
  const p = form.participants;
  return (
    <>
      <PageHeader title={doc.title} sub={`${doc.kind} ・ 自動保存ずみ ${form.autosavedAt}`}>
        <span className="hidden items-center gap-2 md:flex">
          <Button variant="link" href={`/documents/${id}/history`}>履歴</Button>
          <Button variant="secondary">保存</Button>
          <Button href={`/documents/${id}/confirm`}>確認へ進む</Button>
        </span>
      </PageHeader>

      <div className="grid gap-4 md:grid-cols-[200px_1fr] md:gap-6">
        <nav className="flex gap-1.5 overflow-x-auto md:flex-col md:gap-0.5 md:self-start md:rounded-[10px] md:border md:border-line md:bg-surface md:p-2">
          {form.sectionNav.map((s, i) => (
            <a key={s} href="#" className={`whitespace-nowrap rounded-full px-2.5 py-0.5 text-xs md:rounded-md md:px-3 md:py-2 md:text-sm ${i === 0 ? "bg-primary-soft text-primary font-medium" : "bg-bg text-sub md:bg-transparent md:text-ink"}`}>
              {s}
            </a>
          ))}
        </nav>

        <div className="space-y-4">
          <Card title="1 基本">
            <div className="flex flex-wrap gap-x-12 gap-y-3">
              <RadioGroup label="学内か学外か" name="place" options={["学内", "学外"]} value={form.basic.place} />
              <RadioGroup label="行事か集会か" name="type" options={["行事", "集会"]} value={form.basic.type} />
            </div>
            <Field label="行事名" value={form.basic.name} />
            <div className="grid gap-3 md:grid-cols-2 md:gap-4">
              <Field label="主催" value={form.basic.organizer} />
              <Field label="目的" value={form.basic.purpose} />
            </div>
          </Card>

          <Card title="4 参加者" action={<Badge tone="info">{members.length}人中 {p.selectedCount}人を選択（最大{p.max}人）</Badge>}>
            <p className="text-xs text-sub md:text-sm">部員の一覧からチェックで選びます。登録していない人は足せません。</p>
            <ul className="overflow-hidden rounded-lg border border-line">
              {members.map((m) => (
                <li key={m.id} className="border-b border-line last:border-b-0">
                  <label className="flex items-center gap-3 px-3.5 py-2.5">
                    <input type="checkbox" defaultChecked={p.selectedMemberIds.includes(m.id)} className="size-[18px] accent-primary" />
                    <span className="w-20 text-sub">{m.studentId}</span>
                    <span>{m.name}</span>
                  </label>
                </li>
              ))}
            </ul>
            <div className="grid gap-3 md:grid-cols-2 md:gap-4">
              <Field label="引率者（顧問から選ぶ）" value={p.advisor} />
              <Field label="学外の参加団体・人数（自由記入）" value={p.externalGroups} />
            </div>
          </Card>

          <div className="flex flex-col gap-3 md:flex-row md:items-center md:justify-between">
            <Note>保存するときに、何を変えたかを一言メモで残せます。</Note>
            <div className="flex items-center gap-2">
              <span className="md:hidden"><Button variant="link" href={`/documents/${id}/history`}>履歴</Button></span>
              <Button variant="secondary" full>保存</Button>
              <Button href={`/documents/${id}/confirm`} full>確認へ進む</Button>
            </div>
          </div>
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
