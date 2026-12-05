import { AutoValue, Badge, Button, Card, Field, KeepAfterGraduation, PageHeader, PhoneNote } from "@/components/ui";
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
            <AutoValue label="学生番号（メールアドレスから自動で入ります）">{me.studentId}</AutoValue>
            <AutoValue label="学科（学生番号から自動で入ります）">{me.faculty} {me.department}</AutoValue>
          </div>
          <Field label="氏名" value={me.name} />
          <div className="grid gap-3 md:grid-cols-2 md:gap-4">
            <Field label="電話番号" value={me.phone} />
            <Field label="卒業予定の年度" value={`${me.graduationYear} 年度`} />
          </div>
          <PhoneNote />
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
