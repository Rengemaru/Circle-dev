import Link from "next/link";
import AppShell from "@/components/AppShell";
import { Badge, Button, Card, Note, PageHeader } from "@/components/ui";
import { getActivity, getCircle, getDrafts, getMe, getTodos } from "@/lib/mock";

export default function HomePage() {
  const me = getMe();
  const todos = getTodos();
  const drafts = getDrafts();
  return (
    <AppShell>
      <PageHeader title="ホーム" sub={getCircle().name}>
        <span className="hidden md:block"><Button href="/documents/new">新しく作る</Button></span>
      </PageHeader>

      <section className="flex flex-col gap-2.5 rounded-[10px] border border-line bg-surface p-4 md:flex-row md:items-center md:justify-between md:px-6 md:py-5">
        <div className="flex flex-col gap-1.5 md:flex-row md:items-center md:gap-4">
          <div>
            <div className="text-[15px] font-bold">{me.name}</div>
            <div className="text-xs text-sub">{me.studentId} ・ {me.faculty} {me.department}</div>
          </div>
          <div className="flex flex-wrap gap-1.5">
            {me.memberships.map((m) => (
              <Badge key={m.circleId} tone={m.circleAdmin ? "info" : "neutral"}>{m.circle} ・ {m.role}</Badge>
            ))}
          </div>
        </div>
        <Button variant="link" href="/profile">プロフィールを直す</Button>
      </section>

      <div className="grid gap-4 md:grid-cols-[1fr_400px] md:gap-6">
        <div className="space-y-4">
          <Card title={<span className="flex items-center gap-2">やること {todos.length > 0 && <Badge tone="warning">{todos.length} 件</Badge>}</span>}>
            {todos.length === 0 ? (
              <div className="space-y-3 py-2">
                <p>今やることはありません。</p>
                <Button href="/documents/new">新しく作る</Button>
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

          <Card title="作成中の書類" action={<Button variant="link" href="/documents">すべての書類を見る</Button>}>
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
    </AppShell>
  );
}
