import { Badge, Button, Card, Field, KeepAfterGraduation, Note, PageHeader } from "@/components/ui";
import { getMe } from "@/lib/mock";

export default function ProfilePage() {
  const me = getMe();
  return (
    <>
      <PageHeader title="プロフィールを直す" sub="書類の責任者欄や名簿に自動で入る内容です。">
        <Button variant="secondary" href="/">ホームに戻る</Button>
      </PageHeader>
      <div className="max-w-[720px] space-y-4">
        <Card>
          <div className="grid gap-3 md:grid-cols-2 md:gap-4">
            <Field label="学生番号（変えられません）" value={me.studentId} readOnly />
            <Field label="氏名" value={me.name} />
          </div>
          <div className="rounded-md bg-bg px-3 py-2.5">
            <span className="mr-2 text-xs text-sub">学科（学生番号から自動で入ります）</span>
            {me.faculty} {me.department}
          </div>
          <div className="grid gap-3 md:grid-cols-2 md:gap-4">
            <Field label="電話番号" value={me.phone} />
            <Field label="卒業予定の年度" value={`${me.graduationYear} 年度`} />
          </div>
          <Note>電話番号は、書類の責任者・代表者・役員の欄にだけ使います。</Note>
          <KeepAfterGraduation value={me.keepAfterGraduation} />
          <div className="flex justify-end"><Button>保存する</Button></div>
        </Card>
        <Card title="入っているサークル">
          {me.memberships.map((m) => (
            <div key={m.circleId} className="flex items-center justify-between">
              <span>{m.circle}</span>
              <Badge tone={m.circleAdmin ? "info" : "neutral"}>{m.role}</Badge>
            </div>
          ))}
          <Button variant="link" href="/join">ほかのサークルに入部申請する</Button>
        </Card>
      </div>
    </>
  );
}
