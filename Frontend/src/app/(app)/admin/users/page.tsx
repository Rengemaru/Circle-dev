"use client";

// 全体の管理：利用者（GET /admin/users、POST /admin/users/:id/suspend・resume・phone_views）。
// 一覧には電話番号が入っていない。見るときだけ理由と名前を入れて取りに行く（PhoneCell）。
// 停止・再開・電話番号の表示は強い操作なので、操作した人の名前を入れる。
import { useEffect, useState } from "react";
import { usePathname, useRouter, useSearchParams } from "next/navigation";
import ConfirmButton from "@/components/ConfirmButton";
import PhoneCell from "@/components/PhoneCell";
import { OperatorNameField, ReasonField, useDebounced } from "@/components/admin";
import { ErrorView, Loading } from "@/components/states";
import { Badge, Button, Callout, DataList, Item, Note, PageHeader, SelectField, TextField } from "@/components/ui";
import { api, fieldErrors, query, type ApiError } from "@/lib/api";
import { personName, rolesText } from "@/lib/format";
import type { AdminUser, Paged } from "@/lib/types";
import { useApi } from "@/lib/useApi";

const PER = 50;

const statusBadge = (u: AdminUser) => (u.suspended ? <Badge tone="danger">停止中</Badge> : !u.registered ? <Badge>登録まだ</Badge> : <Badge tone="success">利用中</Badge>);
const circlesText = (u: AdminUser) =>
  u.circles.length ? u.circles.map((c) => `${c.name}（${rolesText(c.roles)}）`).join("、") : <span className="text-xs text-sub">入っていません</span>;

export default function AdminUsersPage() {
  const search = useSearchParams();
  const router = useRouter();
  const pathname = usePathname();
  const status = search.get("status") ?? "all";
  const page = Math.max(Number(search.get("page")) || 1, 1);
  const [q, setQ] = useState(search.get("q") ?? "");
  const debounced = useDebounced(q);
  const go = (next: { q?: string | null; status?: string; page?: number }) => {
    const merged = { q: search.get("q"), status, page: 1, ...next };
    router.replace(pathname + query({ q: merged.q, status: merged.status === "all" ? "" : merged.status, page: merged.page > 1 ? merged.page : "" }), { scroll: false });
  };
  useEffect(() => {
    if (debounced !== (search.get("q") ?? "")) go({ q: debounced });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [debounced]);

  const list = useApi<{ users: AdminUser[] } & Paged>(`/admin/users${query({ q: search.get("q"), status, page, per: PER })}`, { keepPrevious: true });
  const last = list.data ? Math.max(Math.ceil(list.data.total / list.data.per), 1) : 1;

  const phone = (u: AdminUser) => (u.super_admin ? <span className="text-xs text-sub">—</span> : <PhoneCell user={u} />);
  const toggle = (u: AdminUser) => (u.super_admin ? <span className="text-xs text-sub">全体の管理者</span> : <SuspendButton user={u} onDone={list.reload} />);

  return (
    <>
      <PageHeader title="利用者" sub={list.data ? `全体の管理 ・ ${list.data.total.toLocaleString()} 人` : "全体の管理"} />
      <Callout tone="primary">電話番号は、緊急のときだけ見られます。見るたびに理由と操作した人の名前を入れ、記録に残します。「隠す」を押すか、画面を開き直すと非表示に戻ります。</Callout>
      <div className="grid grid-cols-2 gap-2 md:flex md:gap-3">
        <TextField label="氏名・学生番号で探す" value={q} onChange={setQ} inputMode="search" placeholder="メールでも探せます" className="md:w-[280px]" />
        <SelectField
          label="状態"
          value={status}
          onChange={(v) => go({ status: v })}
          options={[{ value: "all", label: "すべて" }, { value: "active", label: "利用中" }, { value: "suspended", label: "停止中" }]}
          className="md:w-[160px]"
        />
      </div>
      {list.error ? (
        <ErrorView error={list.error} retry={list.reload} />
      ) : !list.data ? (
        <Loading />
      ) : (
        <>
          <DataList
            rows={list.data.users}
            rowKey={(u) => u.id}
            empty={search.get("q") || status !== "all" ? "この絞り込みに合う人はいません。" : "利用者はまだいません。"}
            columns={[
              { header: "氏名", cell: (u) => <>{personName(u.name)}<div className="text-xs text-sub">{u.email}</div></> },
              { header: "学生番号", cell: (u) => u.student_id ?? <span className="text-xs text-sub">なし</span>, width: "w-24" },
              { header: "入っているサークル", cell: circlesText, width: "w-48" },
              { header: "電話番号", cell: phone, width: "w-64" },
              { header: "状態", cell: statusBadge, width: "w-24" },
              { header: "操作", cell: toggle, width: "w-28" },
            ]}
            card={(u) => (
              <Item
                title={personName(u.name)}
                badges={statusBadge(u)}
                meta={<>{u.student_id ?? "学生番号なし"} ・ {u.email}<div>{circlesText(u)}</div></>}
                body={<div className="flex flex-wrap items-center gap-x-2">電話番号：{phone(u)}</div>}
                actions={toggle(u)}
              />
            )}
          />
          <div className="flex flex-wrap items-center justify-between gap-2">
            <Note>{list.data.total} 人のうち {list.data.users.length} 人を出しています（{page} / {last} ページ）。</Note>
            {last > 1 && (
              <div className="flex gap-2">
                <Button variant="secondary" onClick={() => go({ page: page - 1 })} disabled={page <= 1}>前へ</Button>
                <Button variant="secondary" onClick={() => go({ page: page + 1 })} disabled={page >= last}>次へ</Button>
              </div>
            )}
          </div>
        </>
      )}
      <Note>全体の管理者のアカウントは停止できません。停止された人は、次の操作からこのシステムを使えなくなります（ログアウトはできます）。</Note>
    </>
  );
}

// 停止する（理由と名前）・再開する（名前）。
function SuspendButton({ user, onDone }: { user: AdminUser; onDone: () => void }) {
  const [reason, setReason] = useState("");
  const [operator, setOperator] = useState("");
  const suspending = !user.suspended;
  return (
    <ConfirmButton
      label={suspending ? "停止する" : "再開する"}
      variant="link"
      title={suspending ? `${personName(user.name)}を停止しますか` : `${personName(user.name)}を再開しますか`}
      confirmLabel={suspending ? "停止する" : "再開する"}
      confirmVariant={suspending ? "danger" : "primary"}
      onOpen={() => { setReason(""); setOperator(""); }}
      errorFields={["reason", "operator_name"]}
      onConfirm={async () => {
        await api("POST", `/admin/users/${user.id}/${suspending ? "suspend" : "resume"}`, suspending ? { reason, operator_name: operator } : { operator_name: operator });
        onDone();
      }}
    >
      {(error: ApiError | null) => {
        const errors = fieldErrors(error);
        return (
          <>
            <p className="font-medium">{personName(user.name)}{user.student_id && `（${user.student_id}）`}</p>
            {suspending ? (
              <>
                <p>停止すると、この人は次の操作からこのシステムを使えなくなります。入っているサークルや書類はそのまま残ります。</p>
                <ReasonField label="停止する理由" value={reason} onChange={setReason} error={errors.reason} />
              </>
            ) : (
              <p>再開すると、この人はまたこのシステムを使えるようになります。</p>
            )}
            <OperatorNameField value={operator} onChange={setOperator} error={errors.operator_name} />
            {suspending && <Note>理由は操作の記録にだけ残ります（利用者の一覧には出ません）。</Note>}
          </>
        );
      }}
    </ConfirmButton>
  );
}
