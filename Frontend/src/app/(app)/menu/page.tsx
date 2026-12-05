"use client";

import Link from "next/link";
import { logout } from "@/components/states";
import { PageHeader } from "@/components/ui";
import { useCircle } from "@/lib/circle";
import { useSession } from "@/lib/session";

// スマホ幅のメニュー。管理の画面はここから開く。出す項目は、本人の役（GET /me）で決まる。
export default function MenuPage() {
  const { me } = useSession();
  const circle = useCircle();
  const groups = [
    ...(circle.admin
      ? [{ title: `サークルの管理（${circle.name ?? ""}）`, items: [["部員の管理", circle.path("/manage/members")], ["役員の変更", circle.path("/manage/officers")], ["サークルの設定", circle.path("/manage/settings")], ["操作の記録", circle.path("/manage/audit")]] }]
      : []),
    ...(me.user.super_admin
      ? [{ title: "全体の管理（執行部）", items: [["サークル", "/admin/circles"], ["利用者", "/admin/users"], ["全体の操作の記録", "/admin/audit"], ["全体の設定", "/admin/settings"]] }]
      : []),
    { title: "自分", items: [["プロフィールを直す", "/profile"]] },
  ];
  return (
    <>
      <PageHeader title="メニュー" sub="スマホでは、管理の画面はここから開きます。" />
      {groups.map((g) => (
        <section key={g.title} className="rounded-[10px] border border-line bg-surface p-2">
          <h2 className="px-3 py-1.5 text-xs text-sub">{g.title}</h2>
          {g.items.map(([label, href]) => (
            <Link key={href} href={href} className="flex min-h-11 items-center rounded-md px-3 py-2">{label}</Link>
          ))}
        </section>
      ))}
      <section className="rounded-[10px] border border-line bg-surface p-2">
        <button type="button" onClick={logout} className="flex min-h-11 w-full items-center rounded-md px-3 py-2 text-left">ログアウト</button>
      </section>
    </>
  );
}
