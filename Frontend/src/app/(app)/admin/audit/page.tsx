import { Badge, DataList, Field, Item, MockNote, Note, PageHeader } from "@/components/ui";
import { getAllAuditLogs } from "@/lib/mock";

const scope = (c: string | null) => c ?? <span className="text-xs text-sub">全体</span>;

export default function AdminAuditPage() {
  return (
    <>
      <MockNote />
      <PageHeader title="全体の操作の記録" sub="すべてのサークルと、全体の管理者の操作の記録です。" />
      <div className="grid grid-cols-2 gap-2 md:flex md:gap-3">
        <Field label="期間" value="2026-10-01 〜 2026-12-04" className="col-span-2 md:w-[260px]" />
        <Field label="サークル" value="すべて" className="md:w-[200px]" />
        <Field label="操作の種類" value="すべて" className="md:w-[200px]" />
      </div>
      <DataList
        rows={getAllAuditLogs()}
        rowKey={(l) => l.at + l.action}
        columns={[
          { header: "日時", cell: (l) => l.at, width: "w-40" },
          { header: "誰が", cell: (l) => l.actor, width: "w-36" },
          { header: "サークル", cell: (l) => scope(l.circle), width: "w-36" },
          { header: "何を", cell: (l) => l.action, width: "w-44" },
          { header: "対象・理由", cell: (l) => l.target },
        ]}
        card={(l) => <Item title={l.action} badges={<Badge>{l.circle ?? "全体"}</Badge>} body={l.target} meta={`${l.at} ・ ${l.actor}`} />}
      />
      <Note>記録は書き換えも削除もできません。</Note>
    </>
  );
}
