import ConfirmButton from "@/components/ConfirmButton";
import { Actions, Badge, Button, DataList, Field, Item, MockNote, Note, PageHeader } from "@/components/ui";
import { getCircles, getSettings } from "@/lib/mock";

type Circle = ReturnType<typeof getCircles>[number];
const none = <span className="text-xs text-sub">いません</span>;
const status = (c: Circle) =>
  c.status === "active" ? <Badge tone="success">活動中</Badge> : c.status === "no_admin" ? <Badge tone="danger">管理者がいません</Badge> : <Badge>止まっています</Badge>;
const actions = (c: Circle) =>
  c.status === "no_admin" ? (
    <Button>管理者を指定</Button>
  ) : c.status === "stopped" ? (
    <Button variant="link">再開する</Button>
  ) : (
    <Actions>
      <Button variant="link">管理者を指定</Button>
      <ConfirmButton label="止める" variant="link" title={`${c.name}を止めますか`} confirmLabel="止める" confirmVariant="danger">
        <p>止まっている間は、読むだけになります。</p>
        <p>書類を見る・PDF を出すことはできます。</p>
        <p>作る・直す・確定・入部申請・受理はできなくなります。</p>
        <Field label="操作した人の名前" />
        <Note>再開できるのは全体の管理者です。止めたことは操作の記録に残ります。</Note>
      </ConfirmButton>
    </Actions>
  );

export default function CirclesPage() {
  return (
    <>
      <MockNote />
      <PageHeader title="サークル" sub={`全体の管理 ・ ${getSettings().circleCount} 団体`}>
        <Button>サークルを作る</Button>
      </PageHeader>
      <div className="grid grid-cols-2 gap-2 md:flex md:gap-3">
        <Field label="団体名で探す" className="md:w-[280px]" />
        <Field label="状態" value="すべて" className="md:w-[180px]" />
      </div>
      <DataList
        rows={getCircles()}
        rowKey={(c) => c.id}
        columns={[
          { header: "団体名", cell: (c) => c.name },
          { header: "部員", cell: (c) => `${c.members} 人`, width: "w-20" },
          { header: "部長", cell: (c) => c.president ?? none, width: "w-36" },
          { header: "副部長", cell: (c) => c.vice ?? none, width: "w-36" },
          { header: "状態", cell: status, width: "w-40" },
          { header: "操作", cell: actions, width: "w-56" },
        ]}
        card={(c) => <Item title={c.name} badges={status(c)} meta={c.president ? `${c.members} 人 ・ 部長 ${c.president} ・ 副部長 ${c.vice}` : `${c.members} 人 ・ 部長と副部長がいません`} actions={actions(c)} />}
      />
      <Note>部長と副部長が退部や卒業でいなくなったサークルは、「管理者がいません」と表示されます。</Note>
    </>
  );
}
