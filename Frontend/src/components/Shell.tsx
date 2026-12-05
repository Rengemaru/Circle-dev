"use client";

// ナビのうち「今どの画面にいるか」で見た目が変わる部分。
// 今いる場所（URL）は表示のときにしか分からないので、小さな部品に分けてある。
// AppShell が Suspense で包み、分かるまでは path="" の見た目（どれも選ばれていない状態）を出す。
import Link from "next/link";
import { usePathname } from "next/navigation";

export type Role = { circleAdmin: boolean; superAdmin: boolean };

const manageTabs = [
  { href: "/manage/members", label: "部員の管理" },
  { href: "/manage/officers", label: "役員の変更" },
  { href: "/manage/settings", label: "サークルの設定" },
  { href: "/manage/audit", label: "操作の記録" },
];
const adminTabs = [
  { href: "/admin/circles", label: "サークル" },
  { href: "/admin/users", label: "利用者" },
  { href: "/admin/audit", label: "全体の操作の記録" },
  { href: "/admin/settings", label: "全体の設定" },
];

function sectionOf(path: string) {
  if (path === "") return "";
  if (path === "/" || path.startsWith("/profile")) return "home";
  if (path === "/documents/new") return "new";
  if (path.startsWith("/documents")) return "docs";
  if (path.startsWith("/manage")) return "manage";
  if (path.startsWith("/admin")) return "admin";
  return "menu";
}

// PC 幅：ヘッダーの中のナビ
export function HeaderNavView({ path, circleAdmin, superAdmin }: Role & { path: string }) {
  const section = sectionOf(path);
  const nav = [
    { key: "home", href: "/", label: "ホーム" },
    { key: "docs", href: "/documents", label: "書類" },
    { key: "new", href: "/documents/new", label: "新しく作る" },
    ...(circleAdmin ? [{ key: "manage", href: "/manage/members", label: "サークルの管理" }] : []),
    ...(superAdmin ? [{ key: "admin", href: "/admin/circles", label: "全体の管理" }] : []),
  ];
  return (
    <nav className="hidden md:flex items-center gap-1">
      {nav.map((n) => (
        <Link key={n.key} href={n.href} className={`rounded-md px-3 py-2 ${section === n.key ? "bg-primary-soft text-primary font-medium" : ""}`}>
          {n.label}
        </Link>
      ))}
    </nav>
  );
}
export function HeaderNav(role: Role) {
  return <HeaderNavView path={usePathname()} {...role} />;
}

// PC 幅：管理の画面でヘッダーの下に出るタブ
export function SubTabsView({ path }: { path: string }) {
  const section = sectionOf(path);
  const tabs = section === "manage" ? manageTabs : section === "admin" ? adminTabs : null;
  if (!tabs) return null;
  return (
    <nav className="hidden md:block border-t border-line">
      <div className="mx-auto flex max-w-[1200px] gap-1 px-10">
        {tabs.map((t) => (
          <Link key={t.href} href={t.href} className={`px-3 py-2.5 ${path === t.href ? "border-b-2 border-primary text-primary font-medium" : "text-sub"}`}>
            {t.label}
          </Link>
        ))}
      </div>
    </nav>
  );
}
export function SubTabs() {
  return <SubTabsView path={usePathname()} />;
}

// スマホ幅：下のタブ
export function BottomTabsView({ path }: { path: string }) {
  const section = sectionOf(path);
  const active = section === "manage" || section === "admin" ? "menu" : section;
  const tabs = [
    { key: "home", href: "/", label: "ホーム" },
    { key: "docs", href: "/documents", label: "書類" },
    { key: "new", href: "/documents/new", label: "作る" },
    { key: "menu", href: "/menu", label: "メニュー" },
  ];
  return (
    <nav className="fixed inset-x-0 bottom-0 flex border-t border-line bg-surface px-2 py-1 md:hidden">
      {tabs.map((b) => (
        <Link key={b.key} href={b.href} className={`flex min-h-11 flex-1 items-center justify-center ${active === b.key ? "text-primary font-medium" : "text-xs text-sub"}`}>
          {b.label}
        </Link>
      ))}
    </nav>
  );
}
export function BottomTabs() {
  return <BottomTabsView path={usePathname()} />;
}
