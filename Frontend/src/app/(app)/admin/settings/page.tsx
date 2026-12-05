import { Button, Card, Field, MockNote, Note, PageHeader } from "@/components/ui";
import { getSettings } from "@/lib/mock";

export default function AdminSettingsPage() {
  const s = getSettings();
  return (
    <>
      <MockNote />
      <PageHeader title="全体の設定" sub="全体の管理" />
      <div className="max-w-[720px] space-y-4">
        <Card title="過去の記録の保存期限">
          <Field label="年数（年）" value={String(s.retentionYears)} className="max-w-[140px]" />
          <Note>最後の更新からこの年数がたった書類・行事・操作の記録は、自動で消えます。PDF は保存せず、出すたびに作ります。</Note>
          <div className="flex justify-end"><Button>保存する</Button></div>
        </Card>
      </div>
    </>
  );
}
