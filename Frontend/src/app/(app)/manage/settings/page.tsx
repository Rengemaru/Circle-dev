import { Actions, Button, Card, DataList, Field, Item, Note, PageHeader } from "@/components/ui";
import { getAdvisors, getCircle } from "@/lib/mock";

const edit = (
  <Actions>
    <Button variant="link">直す</Button>
    <Button variant="link">外す</Button>
  </Actions>
);

export default function CircleSettingsPage() {
  const circle = getCircle();
  return (
    <>
      <PageHeader title="サークルの設定" sub={circle.name} />
      <div className="max-w-[820px] space-y-4">
        <Card title="基本">
          <div className="grid gap-3 md:grid-cols-[1fr_200px] md:gap-4">
            <Field label="団体名（変えられません）" value={circle.name} readOnly />
            <Field label="部室番号" value={circle.roomNumber} />
          </div>
          <Note>団体名の変更は執行部に連絡してください。部室番号は、クラブハウス使用申請書と部室借用誓約書に入ります。</Note>
          <div className="flex justify-end"><Button>保存する</Button></div>
        </Card>
        <Card title="顧問" action={<Button variant="secondary">顧問を足す</Button>}>
          <Note>顧問はログインしません。書類の顧問欄と、引率者の選択肢に使います。</Note>
          <DataList
            rows={getAdvisors()}
            rowKey={(a) => a.name}
            columns={[
              { header: "氏名", cell: (a) => a.name },
              { header: "職名", cell: (a) => a.title, width: "w-36" },
              { header: "電話番号", cell: (a) => a.phone, width: "w-40" },
              { header: "操作", cell: () => edit, width: "w-32" },
            ]}
            card={(a) => <Item title={a.name} meta={`${a.title} ・ ${a.phone}`} actions={edit} />}
          />
        </Card>
      </div>
    </>
  );
}
