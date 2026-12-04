import MemberList from "@/components/MemberList";
import { Actions, Badge, Button, DataList, Item, PageHeader } from "@/components/ui";
import { getCircle, getJoinRequests, getMembers, getWithdrawnMembers } from "@/lib/mock";

const ops = (
  <Actions>
    <Button>受理</Button>
    <Button variant="secondary">却下</Button>
    <Button variant="danger">ブロック</Button>
  </Actions>
);

export default function MembersPage() {
  const circle = getCircle();
  const requests = getJoinRequests();
  const withdrawn = getWithdrawnMembers();
  const count = (n: number) => <Badge tone={n >= 3 ? "warning" : "neutral"}>{n} 回目</Badge>;
  return (
    <>
      <PageHeader title="部員の管理" sub={`${circle.name} ・ 部員 ${circle.memberCount} 人`} />

      <h2 className="text-[15px] font-bold md:text-lg">入部申請（{requests.length} 件）</h2>
      <DataList
        rows={requests}
        rowKey={(r) => r.id}
        columns={[
          { header: "氏名", cell: (r) => r.name },
          { header: "学生番号", cell: (r) => r.studentId, width: "w-28" },
          { header: "学科", cell: (r) => r.department, width: "w-40" },
          { header: "申請した日", cell: (r) => r.date, width: "w-32" },
          { header: "回数", cell: (r) => count(r.count), width: "w-24" },
          { header: "操作", cell: () => ops, width: "w-72" },
        ]}
        card={(r) => <Item title={r.name} badges={count(r.count)} meta={`${r.studentId} ・ ${r.department} ・ ${r.date} に申請`} actions={ops} />}
      />

      <h2 className="text-[15px] font-bold md:text-lg">部員（{circle.memberCount} 人）</h2>
      <MemberList members={getMembers()} />

      <h2 className="text-[15px] font-bold md:text-lg">退部した人（退部届がまだ {withdrawn.filter((m) => m.withdrawalForm === "none").length} 人）</h2>
      <DataList
        rows={withdrawn}
        rowKey={(m) => m.id}
        columns={[
          { header: "氏名", cell: (m) => m.name },
          { header: "学生番号", cell: (m) => m.studentId, width: "w-28" },
          { header: "退部にした日", cell: (m) => m.withdrawnAt, width: "w-36" },
          { header: "退部届", cell: () => <Badge tone="warning">まだ</Badge>, width: "w-28" },
          { header: "操作", cell: () => <Button variant="link" href="/documents/new">退部届を作る</Button>, width: "w-36" },
        ]}
        card={(m) => <Item title={m.name} badges={<Badge tone="warning">退部届：まだ</Badge>} meta={`${m.studentId} ・ ${m.withdrawnAt} に退部`} actions={<Button variant="link" href="/documents/new">退部届を作る</Button>} />}
      />
    </>
  );
}
