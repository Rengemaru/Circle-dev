import { Actions, Badge, Button, DataList, Field, Item, Note, PageHeader } from "@/components/ui";
import { getCircle, getDocuments, getSettings, type Doc } from "@/lib/mock";

const status = (d: Doc) => (d.status === "confirmed" ? <Badge tone="success">確定</Badge> : <Badge tone="warning">作成中</Badge>);
const actions = (d: Doc) =>
  d.status === "confirmed" ? (
    <Actions>
      <Button variant="secondary">PDF</Button>
      <Button variant="link" href={`/documents/${d.id}/confirm`}>内容を見る</Button>
      <Button variant="link">複製</Button>
      <Button variant="link" href={`/documents/${d.id}/history`}>履歴</Button>
    </Actions>
  ) : (
    <Actions>
      <Button variant="secondary" href={`/documents/${d.id}/edit`}>続きを書く</Button>
      <Button variant="link" href={`/documents/${d.id}/history`}>履歴</Button>
    </Actions>
  );

export default function DocumentsPage() {
  const docs = getDocuments();
  return (
    <>
      <PageHeader title="書類" sub={`${getCircle().name}の書類。行事の申請と報告は、同じ行事名で並びます。`}>
        <span className="hidden md:block"><Button href="/documents/new">新しく作る</Button></span>
      </PageHeader>
      <div className="grid grid-cols-2 gap-2 md:flex md:gap-3">
        <Field label="行事名・書類名で探す" className="col-span-2 md:w-[280px]" />
        <Field label="書類の種類" value="すべて" className="md:w-[200px]" />
        <Field label="状態" value="すべて" className="md:w-[140px]" />
        <Field label="作成者" value="すべて" className="hidden md:block md:w-[160px]" />
      </div>
      <DataList
        rows={docs}
        rowKey={(d) => d.id}
        columns={[
          { header: "行事名・書類名", cell: (d) => d.title },
          { header: "書類の種類", cell: (d) => d.kind, width: "w-48" },
          { header: "状態", cell: status, width: "w-24" },
          { header: "更新日", cell: (d) => d.updatedAt, width: "w-28" },
          { header: "作成者", cell: (d) => d.author, width: "w-28" },
          { header: "操作", cell: actions, width: "w-72" },
        ]}
        card={(d) => <Item title={d.title} badges={status(d)} meta={`${d.kind} ・ ${d.updatedAt} ・ ${d.author}`} actions={actions(d)} />}
      />
      <Note>{docs.length} 件を表示しています。保存期限（{getSettings().retentionYears}年）を過ぎた書類は自動で消えます。</Note>
    </>
  );
}
