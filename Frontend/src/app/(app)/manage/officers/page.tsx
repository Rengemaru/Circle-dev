import { Badge, Button, Callout, Card, DataList, Item, Note, PageHeader } from "@/components/ui";
import { getCircle, getOfficers } from "@/lib/mock";

type Officer = ReturnType<typeof getOfficers>[number];
const permission = (o: Officer) => (o.name ? <Badge tone={o.circleAdmin ? "info" : "neutral"}>{o.circleAdmin ? "サークルの管理者" : "一般"}</Badge> : null);
const person = (o: Officer) => (o.name ? (o.changeTo ? `${o.name} → ${o.changeTo.name}` : o.name) : <span className="text-xs text-sub">決まっていません</span>);

export default function OfficersPage() {
  const officers = getOfficers();
  const changes = officers.filter((o) => o.changeTo);
  return (
    <>
      <PageHeader title="役員の変更" sub={getCircle().name} />
      <Callout>「役員を変更する」を押すと、すぐに権限が切り替わります。役員届の確定は待ちません。変更は操作の記録に残ります。</Callout>
      <DataList
        rows={officers}
        rowKey={(o) => o.role}
        columns={[
          { header: "役", cell: (o) => o.role, width: "w-44" },
          { header: "氏名（部員から選ぶ）", cell: person },
          { header: "学生番号", cell: (o) => o.changeTo?.studentId ?? o.studentId, width: "w-32" },
          { header: "システムの権限", cell: permission, width: "w-44" },
          { header: "", cell: (o) => <Button variant="link">{o.name ? "変える" : "決める"}</Button>, width: "w-20" },
        ]}
        card={(o) => <Item title={o.role} badges={permission(o)} body={person(o)} actions={<Button variant="link">{o.name ? "変える" : "決める"}</Button>} />}
      />
      {changes.length > 0 && (
        <Card title="変わる所">
          {changes.map((o) => (
            <div key={o.role} className="space-y-0.5">
              <div className="rounded bg-danger-soft px-3 py-1.5 text-danger">− {o.role}：{o.name}（サークルの管理者 → 一般）</div>
              <div className="rounded bg-success-soft px-3 py-1.5 text-success">＋ {o.role}：{o.changeTo!.name}（一般 → サークルの管理者）</div>
            </div>
          ))}
        </Card>
      )}
      <div className="flex flex-col gap-3 md:flex-row md:items-center md:justify-between">
        <Note>部長と副部長が 1 人もいなくなる変更はできません。役員届は「新しく作る」から作れます。</Note>
        <div className="flex gap-2">
          <Button variant="secondary" full>やめる</Button>
          <Button full>役員を変更する</Button>
        </div>
      </div>
    </>
  );
}
