"use client";

import { useState } from "react";
import { useRouter } from "next/navigation";
import ConfirmButton from "@/components/ConfirmButton";
import MemberList from "@/components/MemberList";
import { ErrorView, FormError, Loading } from "@/components/states";
import { Actions, Badge, Button, DataList, Item, Note, PageHeader } from "@/components/ui";
import { api, asApiError, type ApiError } from "@/lib/api";
import { useCircle } from "@/lib/circle";
import { formatDate, formatDateTime, personName, roleLabel } from "@/lib/format";
import { useSession } from "@/lib/session";
import type { Block, JoinRequest, Member, Paged } from "@/lib/types";
import { useApi } from "@/lib/useApi";

// 一覧は1回に 200 件まで読む（API の上限）。これより多いときは、下に注意を出す。
const PER = 200;
const h2 = "text-[15px] font-bold md:text-lg";

function More({ meta, shown }: { meta: Paged; shown: number }) {
  if (meta.total <= shown) return null;
  return <Note>{meta.total} 件のうち、先頭の {shown} 件を出しています。</Note>;
}

export default function MembersPage() {
  const circle = useCircle();
  const { me, reload: reloadMe } = useSession();
  const router = useRouter();
  const base = `/circles/${circle.id}`;
  const members = useApi<{ members: Member[] } & Paged>(`${base}/members?per=${PER}`);
  const withdrawn = useApi<{ members: Member[] } & Paged>(`${base}/members?withdrawn=true&per=${PER}`);
  const requests = useApi<{ join_requests: JoinRequest[] } & Paged>(`${base}/join_requests?status=all&per=${PER}`);
  const blocks = useApi<{ blocks: Block[] } & Paged>(`${base}/blocks?per=${PER}`);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<ApiError | null>(null);

  const loadError = members.error ?? withdrawn.error ?? requests.error ?? blocks.error;
  if (loadError) return <ErrorView error={loadError} retry={() => { members.reload(); withdrawn.reload(); requests.reload(); blocks.reload(); }} />;
  if (!members.data || !withdrawn.data || !requests.data || !blocks.data) return <Loading />;

  const reloadAll = () => { members.reload(); withdrawn.reload(); requests.reload(); blocks.reload(); };
  const pending = requests.data.join_requests.filter((r) => r.status === "pending");
  const decided = requests.data.join_requests.filter((r) => r.status !== "pending");
  const notYet = withdrawn.data.members.filter((m) => m.withdrawal_form === "not_yet").length;

  // すぐ終わる操作（受理）。失敗は一覧の上に出す。
  const run = async (action: () => Promise<unknown>) => {
    setBusy(true);
    setError(null);
    try {
      await action();
    } catch (e) {
      setError(asApiError(e));
    } finally {
      setBusy(false);
      reloadAll();
    }
  };
  // 確認のあとの操作。失敗は確認の画面の中に出る。
  const after = async (action: () => Promise<unknown>) => {
    await action();
    reloadAll();
  };

  const withdraw = async (m: Member) => {
    await api("POST", `/memberships/${m.membership_id}/withdraw`);
    if (m.user.id === me.user.id) {
      // 自分を退部にしたら、このサークルの画面はもう開けない
      reloadMe();
      router.replace("/");
      return;
    }
    reloadAll();
  };

  const attempt = (n: number) => <Badge tone={n >= 3 ? "warning" : "neutral"}>{n} 回目</Badge>;
  const who = (r: JoinRequest | Block) => `${personName(r.user.name)}（${r.user.student_id ?? "学生番号なし"}）`;
  const requestOps = (r: JoinRequest) => (
    <Actions>
      <Button onClick={() => run(() => api("POST", `/join_requests/${r.id}/accept`))} disabled={busy}>受理</Button>
      <ConfirmButton label="却下" variant="secondary" title="入部申請を却下しますか" confirmLabel="却下する" confirmVariant="danger" onConfirm={() => after(() => api("POST", `/join_requests/${r.id}/reject`))}>
        <p className="font-medium">{who(r)}</p>
        <Note>却下の理由は本人に伝わりません。本人は、もう一度申請できます。</Note>
      </ConfirmButton>
      <ConfirmButton label="ブロック" variant="danger" title="この人をブロックしますか" confirmLabel="ブロックする" confirmVariant="danger" onConfirm={() => after(() => api("POST", `${base}/blocks`, { user_id: r.user.id }))}>
        <p className="font-medium">{who(r)}</p>
        <p>この人からの入部申請が、この一覧に出なくなります。本人には「申請中」と見えたままで、ブロックしたことは伝わりません。</p>
        <Note>下の「ブロックしている人」から外せます。外すと、隠れていた申請がまた出ます。</Note>
      </ConfirmButton>
    </Actions>
  );
  const withdrawButton = (m: Member) => (
    <ConfirmButton label="退部にする" variant="link" title="退部にしますか" confirmLabel="退部にする" confirmVariant="danger" onConfirm={() => withdraw(m)}>
      <p className="font-medium">{personName(m.user.name)}（{m.user.student_id ?? "学生番号なし"}）</p>
      <p>押した時点でサークルから外れ、「退部届がまだ」の印が付きます。</p>
      {m.roles.length > 0 && <p>{m.roles.map((r) => roleLabel[r]).join("・")}からも外れます。</p>}
      {m.user.id === me.user.id && <p className="text-danger">自分を退部にすると、このサークルの画面は開けなくなります。</p>}
    </ConfirmButton>
  );
  const result = (r: JoinRequest) => (r.status === "accepted" ? <Badge tone="success">受理</Badge> : <Badge tone="danger">却下</Badge>);
  const deleteHistory = (r: JoinRequest) => (
    <ConfirmButton label="履歴を消す" variant="link" title="入部申請の履歴を消しますか" confirmLabel="消す" confirmVariant="danger" onConfirm={() => after(() => api("DELETE", `/join_requests/${r.id}`))}>
      <p className="font-medium">{who(r)} ・ {formatDate(r.created_at)} の申請</p>
      <Note>消すと「何回目」の数え方から外れます。消したことは操作の記録に残ります。</Note>
    </ConfirmButton>
  );
  const unblock = (b: Block) => (
    <ConfirmButton label="外す" variant="link" title="ブロックを外しますか" confirmLabel="外す" onConfirm={() => after(() => api("DELETE", `/blocks/${b.id}`))}>
      <p className="font-medium">{who(b)}</p>
      <Note>外すと、この人からの入部申請がまた一覧に出ます。</Note>
    </ConfirmButton>
  );

  return (
    <>
      <PageHeader title="部員の管理" sub={`${circle.name} ・ 部員 ${members.data.total} 人`} />
      <FormError error={error} />

      <h2 className={h2}>入部申請（{pending.length} 件）</h2>
      <DataList
        rows={pending}
        rowKey={(r) => r.id}
        empty="入部申請はありません。"
        columns={[
          { header: "氏名", cell: (r) => personName(r.user.name) },
          { header: "学生番号", cell: (r) => r.user.student_id ?? "—", width: "w-28" },
          { header: "申請した日", cell: (r) => formatDate(r.created_at), width: "w-32" },
          { header: "回数", cell: (r) => attempt(r.attempt), width: "w-24" },
          { header: "操作", cell: requestOps, width: "w-72" },
        ]}
        card={(r) => <Item title={personName(r.user.name)} badges={attempt(r.attempt)} meta={`${r.user.student_id ?? "—"} ・ ${formatDate(r.created_at)} に申請`} actions={requestOps(r)} />}
      />

      <h2 className={h2}>部員（{members.data.total} 人）</h2>
      <MemberList circleId={circle.id!} members={members.data.members} form="entry" extraAction={withdrawButton} empty="部員はいません。" onChanged={reloadAll} />
      <More meta={members.data} shown={members.data.members.length} />

      <h2 className={h2}>退部した人（退部届がまだ {notYet} 人）</h2>
      <MemberList
        circleId={circle.id!}
        members={withdrawn.data.members}
        form="withdrawal"
        extraAction={(m) => (m.withdrawal_form === "not_yet" ? <Button variant="link" href={circle.path("/documents/new")}>退部届を作る</Button> : null)}
        empty="退部した人はいません。"
        onChanged={reloadAll}
      />
      <More meta={withdrawn.data} shown={withdrawn.data.members.length} />

      <h2 className={h2}>済んだ入部申請（{decided.length} 件）</h2>
      <DataList
        rows={decided}
        rowKey={(r) => r.id}
        empty="受理・却下が済んだ申請はありません。"
        columns={[
          { header: "氏名", cell: (r) => personName(r.user.name) },
          { header: "学生番号", cell: (r) => r.user.student_id ?? "—", width: "w-28" },
          { header: "申請した日", cell: (r) => formatDate(r.created_at), width: "w-32" },
          { header: "結果", cell: (r) => <Actions>{result(r)}{attempt(r.attempt)}</Actions>, width: "w-40" },
          { header: "決めた人・日時", cell: (r) => `${r.decided_by_name ?? "—"} ・ ${formatDateTime(r.decided_at)}`, width: "w-64" },
          { header: "操作", cell: deleteHistory, width: "w-28" },
        ]}
        card={(r) => <Item title={personName(r.user.name)} badges={<>{result(r)}{attempt(r.attempt)}</>} meta={`${r.user.student_id ?? "—"} ・ ${formatDate(r.created_at)} に申請 ・ ${r.decided_by_name ?? "—"} が ${formatDateTime(r.decided_at)} に決めた`} actions={deleteHistory(r)} />}
      />
      <More meta={requests.data} shown={requests.data.join_requests.length} />

      <h2 className={h2}>ブロックしている人（{blocks.data.total} 人）</h2>
      <DataList
        rows={blocks.data.blocks}
        rowKey={(b) => b.id}
        empty="ブロックしている人はいません。"
        columns={[
          { header: "氏名", cell: (b) => personName(b.user.name) },
          { header: "学生番号", cell: (b) => b.user.student_id ?? "—", width: "w-28" },
          { header: "ブロックした人・日", cell: (b) => `${b.blocked_by_name ?? "—"} ・ ${formatDate(b.created_at)}`, width: "w-64" },
          { header: "操作", cell: unblock, width: "w-28" },
        ]}
        card={(b) => <Item title={personName(b.user.name)} meta={`${b.user.student_id ?? "—"} ・ ${b.blocked_by_name ?? "—"} が ${formatDate(b.created_at)} にブロック`} actions={unblock(b)} />}
      />
    </>
  );
}
