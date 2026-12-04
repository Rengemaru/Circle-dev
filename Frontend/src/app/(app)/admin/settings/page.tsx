import { Button, Card, Field, Note, PageHeader } from "@/components/ui";
import { getSettings } from "@/lib/mock";

export default function AdminSettingsPage() {
  const s = getSettings();
  return (
    <>
      <PageHeader title="全体の設定" sub="全体の管理" />
      <div className="max-w-[720px] space-y-4">
        <Card title="過去の記録の保存期限">
          <Field label="年数（年）" value={String(s.retentionYears)} className="max-w-[140px]" />
          <Note>最後の更新からこの年数がたった書類・行事・操作の記録は、自動で消えます。PDF は保存せず、出すたびに作ります。</Note>
          <div className="flex justify-end"><Button>保存する</Button></div>
        </Card>
        <Card title="全体の管理者" action={<Button variant="secondary">足す</Button>}>
          <Note>全体の管理者の印が付いた人です。（この欄は Claude の案。要件メモでは未決）</Note>
          {s.superAdmins.map((a) => (
            <div key={a.name} className="flex items-center justify-between">
              <div>
                <div className="font-medium">{a.name}</div>
                <div className="text-xs text-sub">{a.note}</div>
              </div>
              <Button variant="link">外す</Button>
            </div>
          ))}
        </Card>
      </div>
    </>
  );
}
