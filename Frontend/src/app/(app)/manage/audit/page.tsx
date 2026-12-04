import { DataList, Field, Item, Note, PageHeader } from "@/components/ui";
import { getCircle, getCircleAuditLogs, getSettings } from "@/lib/mock";

export default function CircleAuditPage() {
  return (
    <>
      <PageHeader title="操作の記録" sub={`${getCircle().name}の中で、誰が・いつ・何をしたかの記録です。`} />
      <div className="grid grid-cols-2 gap-2 md:flex md:gap-3">
        <Field label="期間" value="2026-11-01 〜 2026-12-04" className="md:w-[260px]" />
        <Field label="操作の種類" value="すべて" className="md:w-[200px]" />
        <Field label="誰が" value="すべて" className="hidden md:block md:w-[180px]" />
      </div>
      <DataList
        rows={getCircleAuditLogs()}
        rowKey={(l) => l.at + l.action}
        columns={[
          { header: "日時", cell: (l) => l.at, width: "w-40" },
          { header: "誰が", cell: (l) => l.actor, width: "w-32" },
          { header: "何を", cell: (l) => l.action, width: "w-48" },
          { header: "対象", cell: (l) => l.target },
        ]}
        card={(l) => <Item title={l.action} body={l.target} meta={`${l.at} ・ ${l.actor}`} />}
      />
      <Note>記録は書き換えも削除もできません。保存期限（{getSettings().retentionYears}年）を過ぎると自動で消えます。</Note>
    </>
  );
}
