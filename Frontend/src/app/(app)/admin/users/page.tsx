import PhoneCell from "@/components/PhoneCell";
import { Badge, Button, Callout, DataList, Field, Item, MockNote, PageHeader } from "@/components/ui";
import { getSettings, getUsers } from "@/lib/mock";

type User = ReturnType<typeof getUsers>[number];
const status = (u: User) => (u.status === "active" ? <Badge tone="success">利用中</Badge> : <Badge tone="danger">停止中</Badge>);
const toggle = (u: User) => <Button variant="link">{u.status === "active" ? "停止する" : "再開する"}</Button>;
const phone = (u: User) => <PhoneCell name={u.name} studentId={u.studentId} phone={u.phone} initiallyShown={u.phoneShown} />;
const circles = (u: User) => (u.circles.length ? u.circles.join("、") : <span className="text-xs text-sub">入っていません</span>);

export default function UsersPage() {
  return (
    <>
      <MockNote />
      <PageHeader title="利用者" sub={`全体の管理 ・ ${getSettings().userCount.toLocaleString()} 人`} />
      <Callout tone="primary">電話番号は、緊急のときだけ見られます。見るたびに理由と操作した人の名前を入れ、記録に残します。「隠す」を押すか、画面を開き直すと非表示に戻ります。</Callout>
      <div className="grid grid-cols-2 gap-2 md:flex md:gap-3">
        <Field label="氏名・学生番号で探す" className="md:w-[280px]" />
        <Field label="状態" value="すべて" className="md:w-[160px]" />
      </div>
      <DataList
        rows={getUsers()}
        rowKey={(u) => u.studentId}
        columns={[
          { header: "氏名", cell: (u) => u.name },
          { header: "学生番号", cell: (u) => u.studentId, width: "w-28" },
          { header: "入っているサークル", cell: circles, width: "w-40" },
          { header: "卒業予定", cell: (u) => `${u.graduationYear} 年度`, width: "w-28" },
          { header: "電話番号", cell: phone, width: "w-72" },
          { header: "状態", cell: status, width: "w-24" },
          { header: "操作", cell: toggle, width: "w-24" },
        ]}
        card={(u) => <Item title={u.name} badges={status(u)} meta={<>{u.studentId} ・ {circles(u)} ・ {u.graduationYear} 年度に卒業予定</>} body={<div className="flex flex-wrap items-center gap-x-2">電話番号：{phone(u)}</div>} actions={toggle(u)} />}
      />
    </>
  );
}
