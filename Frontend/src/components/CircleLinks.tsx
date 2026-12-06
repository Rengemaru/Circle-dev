"use client";

// ホームの一番上に出す「自分」の欄。
import { rolesText } from "@/lib/format";
import { useSession } from "@/lib/session";
import { Badge, Button } from "./ui";

// ホームの一番上の「自分」。本人（GET /me）の氏名・学生番号・サークルと役。
export function SelfCard() {
  const { me } = useSession();
  return (
    <section className="flex flex-col gap-2.5 rounded-[10px] border border-line bg-surface p-4 md:flex-row md:items-center md:justify-between md:px-6 md:py-5">
      <div className="flex flex-col gap-1.5 md:flex-row md:items-center md:gap-4">
        <div>
          <div className="text-[15px] font-bold">{me.user.name}</div>
          <div className="text-xs text-sub">{me.user.student_id ?? me.user.email}</div>
        </div>
        <div className="flex flex-wrap gap-1.5">
          {me.circles.map((c) => (
            <Badge key={c.id} tone={c.admin ? "info" : "neutral"}>{c.name} ・ {rolesText(c.roles)}</Badge>
          ))}
          {me.user.super_admin && <Badge tone="info">全体の管理者</Badge>}
        </div>
      </div>
      <Button variant="link" href="/profile">プロフィールを直す</Button>
    </section>
  );
}
