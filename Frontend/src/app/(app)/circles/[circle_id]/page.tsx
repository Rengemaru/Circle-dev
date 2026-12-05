import Link from "next/link";
import { CircleName, SelfCard } from "@/components/CircleLinks";
import { Badge, Button, Card, MockNote, Note, PageHeader } from "@/components/ui";
import { getActivity, getDrafts, getTodos } from "@/lib/mock";

// ホーム。やること・作成中の書類・最近の動きは、まだモック（データは src/mock の JSON。API は GET /circles/:circle_id/home の予定）。
// 一番上の「自分」とサークルの名前だけ、本物（GET /me）を出す。
export default async function HomePage({ params }: { params: Promise<{ circle_id: string }> }) {
  const base = `/circles/${(await params).circle_id}`;
  const todos = getTodos(base);
  const drafts = getDrafts();
  return (
    <>
      <MockNote />
      <PageHeader title="ホーム" sub={<CircleName />}>
        <span className="hidden md:block"><Button href={`${base}/documents/new`}>新しく作る</Button></span>
      </PageHeader>

      <SelfCard />

      <div className="grid gap-4 md:grid-cols-[1fr_400px] md:gap-6">
        <div className="space-y-4">
          <Card title={<span className="flex items-center gap-2">やること {todos.length > 0 && <Badge tone="warning">{todos.length} 件</Badge>}</span>}>
            {todos.length === 0 ? (
              <div className="space-y-3 py-2">
                <p>今やることはありません。</p>
                <Button href={`${base}/documents/new`}>新しく作る</Button>
              </div>
            ) : (
              <ul className="space-y-2.5 md:space-y-1.5">
                {todos.map((t) => (
                  <li key={t.text} className="flex flex-col gap-1 md:flex-row md:items-center md:gap-3">
                    <span className="md:w-24"><Badge tone={t.tone}>{t.label}</Badge></span>
                    <span className="flex-1">{t.text}</span>
                    <Button variant="link" href={t.href}>{t.action}</Button>
                  </li>
                ))}
              </ul>
            )}
          </Card>

          <Card title="作成中の書類" action={<Button variant="link" href={`${base}/documents`}>すべての書類を見る</Button>}>
            {drafts.length === 0 && <p className="text-sub">作成中の書類はありません。</p>}
            {drafts.map((d) => (
              <div key={d.id} className="flex flex-col gap-1.5 md:flex-row md:items-center md:justify-between">
                <div>
                  <div className="font-medium">{d.title}</div>
                  <div className="text-xs text-sub">{d.kind} ・ {d.note ?? `${d.updatedAt.slice(5)} に保存 ・ ${d.author}`}</div>
                </div>
                <span><Button variant="secondary" href={`/documents/${d.id}/edit`}>続きを書く</Button></span>
              </div>
            ))}
          </Card>
        </div>

        <Card title="最近の動き" className="self-start">
          {getActivity().map((a) => (
            <Link key={a.at} href={`/documents/${a.documentId}/history`} className="block py-1 md:py-0">
              <div>{a.who} が「{a.title}」を{a.what}</div>
              <div className="text-xs text-sub">{a.at.slice(5)}</div>
            </Link>
          ))}
          <Note>直近の 4 件だけ出します。くわしくは各書類の履歴で見られます。</Note>
        </Card>
      </div>
    </>
  );
}
