"use client";

import ProfileForm from "@/components/ProfileForm";
import { LogoutButton } from "@/components/states";
import { Badge, Button, Card, Note, PageHeader } from "@/components/ui";
import { rolesText } from "@/lib/format";
import { useSession } from "@/lib/session";

export default function ProfilePage() {
  const { me, reload } = useSession();
  return (
    <>
      <PageHeader title="プロフィールを直す" sub="書類の責任者欄や名簿に自動で入る内容です。">
        <Button variant="secondary" href="/">ホームに戻る</Button>
      </PageHeader>
      <div className="max-w-[720px] space-y-4">
        <Card>
          <ProfileForm me={me} mode="profile" onSaved={reload} />
        </Card>
        <Card title="入っているサークル">
          {me.circles.length === 0 && <p className="text-sub">まだどのサークルにも入っていません。</p>}
          {me.circles.map((c) => (
            <div key={c.id} className="flex items-center justify-between">
              <span>{c.name}</span>
              <Badge tone={c.admin ? "info" : "neutral"}>{rolesText(c.roles)}</Badge>
            </div>
          ))}
          {me.user.student_id && <Button variant="link" href="/join">ほかのサークルに入部申請する</Button>}
        </Card>
        <Card title="ログイン">
          <Note>{me.user.email} でログインしています。</Note>
          <LogoutButton />
        </Card>
      </div>
    </>
  );
}
