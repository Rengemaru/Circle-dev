"use client";

// 全体の操作の記録（GET /admin/audit_logs）。すべてのサークルと、全体の管理者の操作。
// 絞り込み（期間・サークル・種類・誰が）とページは URL の ? に入れる（戻るボタンで消えないように）。
// 「誰が」の選択肢は、記録に出てくる人の一覧（GET /admin/audit_logs/actors。退部・停止した人も入る）から作る。
import { usePathname, useRouter, useSearchParams } from "next/navigation";
import { ErrorView, Loading } from "@/components/states";
import { Badge, Button, DataList, Item, Note, PageHeader, SelectField, TextField } from "@/components/ui";
import { fieldErrors, query } from "@/lib/api";
import { adminAuditActions, auditActionLabel, auditActions, auditTarget, systemAuditActions } from "@/lib/auditText";
import { formatDateTime } from "@/lib/format";
import type { AdminAuditLog, AdminCircle, AuditActor, Paged } from "@/lib/types";
import { useApi } from "@/lib/useApi";

const PER = 50;

export default function AdminAuditPage() {
  const search = useSearchParams();
  const router = useRouter();
  const pathname = usePathname();
  const filter = {
    from: search.get("from") ?? "", to: search.get("to") ?? "", circle_id: search.get("circle_id") ?? "",
    action_type: search.get("action_type") ?? "", actor_id: search.get("actor_id") ?? "",
  };
  const page = Math.max(Number(search.get("page")) || 1, 1);
  const go = (next: typeof filter, nextPage = 1) => router.replace(pathname + query({ ...next, page: nextPage > 1 ? nextPage : "" }), { scroll: false });

  const logs = useApi<{ audit_logs: AdminAuditLog[] } & Paged>(`/admin/audit_logs${query({ ...filter, page, per: PER })}`, { keepPrevious: true });
  const circles = useApi<{ circles: AdminCircle[] } & Paged>("/admin/circles?per=200");
  const actors = useApi<{ actors: AuditActor[] }>("/admin/audit_logs/actors");

  const errors = fieldErrors(logs.error?.status === 422 ? logs.error : null);
  const circleOptions = [
    { value: "", label: "すべて" },
    { value: "none", label: "全体（サークルに関係しない）" },
    ...(circles.data?.circles ?? []).map((c) => ({ value: c.id, label: c.name })),
  ];
  const actorOptions = [{ value: "", label: "すべて" }, ...(actors.data?.actors ?? []).map((a) => ({ value: a.id, label: `${a.name ?? "（名前なし）"}（${a.count} 件）` }))];
  const actionOptions = [{ value: "", label: "すべて" }, ...Object.entries({ ...adminAuditActions, ...auditActions, ...systemAuditActions }).map(([value, label]) => ({ value, label }))];
  const who = (l: AdminAuditLog) => `${l.actor_name ?? "—"}${l.operator_name ? `（${l.operator_name}）` : ""}`;
  const scope = (l: AdminAuditLog) => l.circle_name ?? <span className="text-xs text-sub">全体</span>;
  const filtered = Object.values(filter).some(Boolean);
  const last = logs.data ? Math.max(Math.ceil(logs.data.total / logs.data.per), 1) : 1;

  return (
    <>
      <PageHeader title="全体の操作の記録" sub="すべてのサークルと、全体の管理者の操作の記録です。（ ）の中は操作した人の名前です。" />
      <div className="grid grid-cols-2 gap-2 md:flex md:flex-wrap md:gap-3">
        <TextField label="期間（ここから）" type="date" value={filter.from} onChange={(v) => go({ ...filter, from: v })} error={errors.from} className="md:w-[170px]" />
        <TextField label="期間（ここまで）" type="date" value={filter.to} onChange={(v) => go({ ...filter, to: v })} error={errors.to} className="md:w-[170px]" />
        <SelectField label="サークル" value={filter.circle_id} onChange={(v) => go({ ...filter, circle_id: v })} options={circleOptions} className="md:w-[220px]" />
        <SelectField label="操作の種類" value={filter.action_type} onChange={(v) => go({ ...filter, action_type: v })} options={actionOptions} className="md:w-[220px]" />
        <SelectField label="誰が" value={filter.actor_id} onChange={(v) => go({ ...filter, actor_id: v })} options={actorOptions} className="md:w-[200px]" />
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
              { header: "サークル", cell: scope, width: "w-36" },
              { header: "何を", cell: (l) => auditActionLabel(l.action), width: "w-44" },
              { header: "対象・理由", cell: auditTarget },
            ]}
            card={(l) => <Item title={auditActionLabel(l.action)} badges={<Badge>{l.circle_name ?? "全体"}</Badge>} body={auditTarget(l)} meta={`${formatDateTime(l.created_at)} ・ ${who(l)}`} />}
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
      <Note>記録は書き換えも削除もできません。</Note>
    </>
  );
}
