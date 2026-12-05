import Link from "next/link";
import { PageHeader } from "@/components/ui";
import { getMe, isCircleAdmin } from "@/lib/mock";

export default function MenuPage() {
  const groups = [
    ...(isCircleAdmin()
      ? [{ title: "サークルの管理（部長・副部長）", items: [["部員の管理", "/manage/members"], ["役員の変更", "/manage/officers"], ["サークルの設定", "/manage/settings"], ["操作の記録", "/manage/audit"]] }]
      : []),
    ...(getMe().superAdmin
      ? [{ title: "全体の管理（執行部）", items: [["サークル", "/admin/circles"], ["利用者", "/admin/users"], ["全体の操作の記録", "/admin/audit"], ["全体の設定", "/admin/settings"]] }]
      : []),
    { title: "自分", items: [["プロフィールを直す", "/profile"], ["ログアウト", "/login"]] },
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
    </>
  );
}
