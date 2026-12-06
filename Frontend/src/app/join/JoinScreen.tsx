"use client";

import { useEffect, useState } from "react";
import { Empty, ErrorView, FormError, Loading, LogoutButton } from "@/components/states";
import { Badge, Button, Callout, Card, DataList, Item, Note, PageHeader, TextField } from "@/components/ui";
import { api, asApiError, query, type ApiError } from "@/lib/api";
import { formatDate, personName } from "@/lib/format";
import { SessionProvider, useSession } from "@/lib/session";
import type { CircleName, Paged } from "@/lib/types";
import { useApi } from "@/lib/useApi";

// 却下の理由はシステムに持たない。聞き先だけを出す。
const askDirectly = "理由は部長・副部長に直接聞いてください。";
const PER = 200;

function Join() {
  const { me, reload } = useSession();
  const [q, setQ] = useState("");
  const [search, setSearch] = useState("");
  // 打つたびに呼ばないよう、少し待ってから探す。
  useEffect(() => {
    const timer = setTimeout(() => setSearch(q.trim()), 300);
    return () => clearTimeout(timer);
  }, [q]);
  const list = useApi<{ circles: CircleName[] } & Paged>(`/circles${query({ q: search, per: PER })}`, { keepPrevious: true });
  const [busy, setBusy] = useState<string | null>(null);
  const [error, setError] = useState<ApiError | null>(null);

  const canApply = me.user.student_id !== null;
  const member = (id: string) => me.circles.some((c) => c.id === id);
  const pending = (id: string) => me.join_requests.some((r) => r.circle_id === id && r.status === "pending");
  const rejected = (id: string) => me.join_requests.some((r) => r.circle_id === id && r.status === "rejected");

  const apply = async (circle: CircleName) => {
    setBusy(circle.id);
    setError(null);
    try {
      await api("POST", `/circles/${circle.id}/join_requests`);
      reload();
    } catch (e) {
      setError(asApiError(e));
    } finally {
      setBusy(null);
    }
  };

  const state = (c: CircleName) =>
    member(c.id) ? <Badge tone="success">入っています</Badge> : pending(c.id) ? <Badge tone="info">申請中</Badge> : rejected(c.id) ? <Badge tone="danger">却下されました</Badge> : null;
  const action = (c: CircleName) => {
    if (member(c.id)) return <Button variant="link" href={`/circles/${c.id}`}>ホームを開く</Button>;
    if (pending(c.id)) return <span className="text-xs text-sub">返事を待っています</span>;
    if (!canApply) return null;
    return <Button onClick={() => apply(c)} disabled={busy !== null}>{busy === c.id ? "送っています…" : rejected(c.id) ? "もう一度申請する" : "申請する"}</Button>;
  };

  return (
    <div className="min-h-screen">
      <header className="flex items-center justify-between gap-3 border-b border-line bg-surface px-4 py-2 md:px-10">
        <span className="text-[15px] font-bold">サークル書類</span>
        <span className="flex items-center gap-3">
          <span className="hidden text-xs text-sub md:inline">{personName(me.user.name)}</span>
          {me.circles.length > 0 && <Button variant="link" href="/">ホームへ</Button>}
          <LogoutButton variant="link" />
        </span>
      </header>
      <main className="mx-auto max-w-[1200px] space-y-4 px-4 py-5 md:space-y-6 md:px-10 md:py-8">
        <PageHeader title="サークルに入部申請する" sub="部長か副部長が受理すると、そのサークルの書類を作れるようになります。" />
        {!canApply && <Callout>学生番号のないアカウント（教職員など）は、入部申請できません。</Callout>}
        <FormError error={error} />
        <div className="grid gap-4 md:grid-cols-[1fr_380px] md:gap-6">
          <div className="space-y-4 md:order-1">
            <TextField label="サークルを探す" value={q} onChange={setQ} className="md:max-w-[360px]" inputMode="search" placeholder="団体名の一部" />
            {list.error ? (
              <ErrorView error={list.error} retry={list.reload} />
            ) : !list.data ? (
              <Loading />
            ) : (
              <>
                <DataList
                  rows={list.data.circles}
                  rowKey={(c) => c.id}
                  empty={search ? `「${search}」に合うサークルはありません。` : "申請できるサークルがまだありません。"}
                  columns={[
                    { header: "団体名", cell: (c) => c.name },
                    { header: "状態", cell: state, width: "w-40" },
                    { header: "", cell: action, width: "w-40" },
                  ]}
                  card={(c) => <Item title={c.name} badges={state(c)} actions={action(c)} />}
                />
                {list.data.total > list.data.circles.length && <Note>{list.data.total} 件のうち、先頭の {list.data.circles.length} 件を出しています。名前で探してください。</Note>}
              </>
            )}
          </div>
          <Card title="申請の状態" className="order-first self-start md:order-2">
            {me.join_requests.map((r) => (
              <div key={r.id} className="space-y-1">
                <div className="flex items-center justify-between gap-2">
                  <div className="font-medium">{r.circle_name}</div>
                  {r.status === "rejected" ? <Badge tone="danger">却下されました</Badge> : <Badge tone="info">申請中</Badge>}
                </div>
                <div className="text-xs text-sub">
                  {r.attempt > 1 ? `${r.attempt} 回目の申請 ・ ` : ""}
                  {formatDate(r.created_at)} に申請{r.status === "rejected" && r.decided_at ? ` ・ ${formatDate(r.decided_at)} に却下` : ""}
                </div>
                {r.status === "rejected" && <p className="text-xs">{askDirectly}もう一度申請することもできます。</p>}
              </div>
            ))}
            {me.join_requests.length === 0 && <Empty>申請中のサークルはありません。</Empty>}
            {me.circles.length === 0 && <Note>まだどのサークルにも入っていません。受理されるまで書類は作れません。</Note>}
          </Card>
        </div>
      </main>
    </div>
  );
}

export default function JoinScreen() {
  return (
    <SessionProvider>
      <Join />
    </SessionProvider>
  );
}
