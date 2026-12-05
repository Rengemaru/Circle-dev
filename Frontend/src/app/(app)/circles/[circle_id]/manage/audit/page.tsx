"use client";

import { usePathname, useRouter, useSearchParams } from "next/navigation";
import { ErrorView, Loading } from "@/components/states";
import { Button, DataList, Item, Note, PageHeader, SelectField, TextField } from "@/components/ui";
import { fieldErrors, query } from "@/lib/api";
import { auditActionLabel, auditActions, auditTarget } from "@/lib/auditText";
import { useCircle } from "@/lib/circle";
import { formatDateTime, personName } from "@/lib/format";
import type { AuditLog, Member, Paged } from "@/lib/types";
import { useApi } from "@/lib/useApi";

const PER = 50;

// サークルの操作の記録。絞り込み（期間・種類・誰が）とページは URL の ? に入れる（戻るボタンで消えないように）。
export default function CircleAuditPage() {
  const circle = useCircle();
  const search = useSearchParams();
  const router = useRouter();
  const pathname = usePathname();
  const filter = { from: search.get("from") ?? "", to: search.get("to") ?? "", action_type: search.get("action_type") ?? "", actor_id: search.get("actor_id") ?? "" };
  const page = Math.max(Number(search.get("page")) || 1, 1);
  // 絞り込みを変えたら1ページ目に戻る。
  const go = (next: typeof filter, nextPage = 1) => router.replace(pathname + query({ ...next, page: nextPage > 1 ? nextPage : "" }), { scroll: false });

  const logs = useApi<{ audit_logs: AuditLog[] } & Paged>(`/circles/${circle.id}/audit_logs${query({ ...filter, page, per: PER })}`, { keepPrevious: true });
  // 「誰が」の選択肢は、今の部員から作る（退部した人の分は選べない）。
  const members = useApi<{ members: Member[] }>(`/circles/${circle.id}/members?per=200`);

  const errors = fieldErrors(logs.error?.status === 422 ? logs.error : null);
  const actors = [{ value: "", label: "すべて" }, ...(members.data?.members ?? []).map((m) => ({ value: m.user.id, label: personName(m.user.name) }))];
  const actions = [{ value: "", label: "すべて" }, ...Object.entries(auditActions).map(([value, label]) => ({ value, label }))];
  const who = (l: AuditLog) => `${l.actor_name ?? "—"}${l.operator_name ? `（${l.operator_name}）` : ""}`;
  const filtered = Object.values(filter).some(Boolean);
  const last = logs.data ? Math.max(Math.ceil(logs.data.total / logs.data.per), 1) : 1;

  return (
    <>
      <PageHeader title="操作の記録" sub={`${circle.name}の中で、誰が・いつ・何をしたかの記録です。`} />
      <div className="grid grid-cols-2 gap-2 md:flex md:gap-3">
        <TextField label="期間（ここから）" type="date" value={filter.from} onChange={(v) => go({ ...filter, from: v })} error={errors.from} className="md:w-[170px]" />
        <TextField label="期間（ここまで）" type="date" value={filter.to} onChange={(v) => go({ ...filter, to: v })} error={errors.to} className="md:w-[170px]" />
        <SelectField label="操作の種類" value={filter.action_type} onChange={(v) => go({ ...filter, action_type: v })} options={actions} className="md:w-[220px]" />
        <SelectField label="誰が" value={filter.actor_id} onChange={(v) => go({ ...filter, actor_id: v })} options={actors} className="md:w-[180px]" />
      </div>
      {logs.error && logs.error.status !== 422 ? (
        <ErrorView error={logs.error} retry={logs.reload} />
      ) : !logs.data ? (
        logs.error ? null : <Loading />
      ) : (
        <>
          <DataList
            rows={logs.data.audit_logs}
            rowKey={(l) => l.id}
            empty={filtered ? "この絞り込みに合う記録はありません。" : "記録はまだありません。"}
            columns={[
              { header: "日時", cell: (l) => formatDateTime(l.created_at), width: "w-40" },
              { header: "誰が", cell: who, width: "w-40" },
              { header: "何を", cell: (l) => auditActionLabel(l.action), width: "w-52" },
              { header: "対象", cell: auditTarget },
            ]}
            card={(l) => <Item title={auditActionLabel(l.action)} body={auditTarget(l)} meta={`${formatDateTime(l.created_at)} ・ ${who(l)}`} />}
          />
          <div className="flex flex-wrap items-center justify-between gap-2">
            <Note>{logs.data.total} 件のうち {logs.data.audit_logs.length} 件を出しています（{page} / {last} ページ）。</Note>
            {last > 1 && (
              <div className="flex gap-2">
                <Button variant="secondary" onClick={() => go(filter, page - 1)} disabled={page <= 1}>前へ</Button>
                <Button variant="secondary" onClick={() => go(filter, page + 1)} disabled={page >= last}>次へ</Button>
              </div>
            )}
          </div>
        </>
      )}
      <Note>記録は書き換えも削除もできません。保存期限を過ぎると自動で消えます。</Note>
    </>
  );
}
