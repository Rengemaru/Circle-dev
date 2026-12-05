"use client";

// ナビ（PC 幅は上のヘッダー、スマホ幅は下のタブ）。
// サークルの中の画面の URL は /circles/:circle_id/... なので、リンクは今のサークルの番号から作る。
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { useCircle } from "@/lib/circle";
import { useSession } from "@/lib/session";

const manageTabs = [
  { sub: "/manage/members", label: "部員の管理" },
  { sub: "/manage/officers", label: "役員の変更" },
  { sub: "/manage/settings", label: "サークルの設定" },
  { sub: "/manage/audit", label: "操作の記録" },
];
const adminTabs = [
  { href: "/admin/circles", label: "サークル" },
  { href: "/admin/users", label: "利用者" },
  { href: "/admin/audit", label: "全体の操作の記録" },
  { href: "/admin/settings", label: "全体の設定" },
];

// サークルの中の画面なら、/circles/:circle_id より後ろ（"" や "/documents"）。それ以外は null。
function circleSub(path: string) {
  const match = path.match(/^\/circles\/[^/]+(\/.*)?$/);
  return match ? (match[1] ?? "") : null;
}

function sectionOf(path: string) {
  const sub = circleSub(path);
  if (sub === "" || path.startsWith("/profile")) return "home";
  if (sub === "/documents/new") return "new";
  if (sub?.startsWith("/documents") || path.startsWith("/documents")) return "docs";
  if (sub?.startsWith("/manage")) return "manage";
  if (path.startsWith("/admin")) return "admin";
  return "menu";
}

// サークルの切り替え。URL の :circle_id を入れ替えて、同じ種類の画面へ移る。
// 切り替えた先で管理者でなければ、管理の画面からはそのサークルのホームへ。
export function CircleSwitcher() {
  const { me } = useSession();
  const circle = useCircle();
  const path = usePathname();
  const router = useRouter();
  if (!circle.id || !circle.name) return null;
  const options = me.circles.some((c) => c.id === circle.id) ? me.circles : [{ id: circle.id, name: circle.name ?? "", admin: true }, ...me.circles];
  const frame = "flex min-h-11 items-center gap-2 rounded-md border border-line px-3 py-1 md:min-h-0 md:py-1.5";
  if (options.length === 1) return <span className={`${frame} font-medium`}>{circle.name}</span>;
  const go = (id: string) => {
    const target = options.find((c) => c.id === id);
    const sub = circleSub(path) ?? "";
    const allowed = sub.startsWith("/manage") && !(target?.admin || me.user.super_admin) ? "" : sub;
    router.push(`/circles/${id}${allowed}`);
  };
  return (
    <label className={frame}>
      <span className="sr-only">サークルを切り替える</span>
      <select value={circle.id} onChange={(e) => go(e.target.value)} className="max-w-[10rem] bg-transparent font-medium md:max-w-[14rem]">
        {options.map((c) => (
          <option key={c.id} value={c.id}>{c.name}</option>
        ))}
      </select>
    </label>
  );
}

// PC 幅：ヘッダーの中のナビ
export function HeaderNav() {
  const { me } = useSession();
  const circle = useCircle();
  const section = sectionOf(usePathname());
  const nav = [
    ...(circle.id
      ? [
          { key: "home", href: circle.path(), label: "ホーム" },
          { key: "docs", href: circle.path("/documents"), label: "書類" },
          { key: "new", href: circle.path("/documents/new"), label: "新しく作る" },
        ]
      : [{ key: "home", href: "/", label: "ホーム" }]),
    ...(circle.admin ? [{ key: "manage", href: circle.path("/manage/members"), label: "サークルの管理" }] : []),
    ...(me.user.super_admin ? [{ key: "admin", href: "/admin/circles", label: "全体の管理" }] : []),
  ];
  return (
    <nav className="hidden items-center gap-1 md:flex">
      {nav.map((n) => (
        <Link key={n.key} href={n.href} className={`rounded-md px-3 py-2 ${section === n.key ? "bg-primary-soft font-medium text-primary" : ""}`}>
          {n.label}
        </Link>
      ))}
    </nav>
  );
}

// PC 幅：管理の画面でヘッダーの下に出るタブ
export function SubTabs() {
  const { me } = useSession();
  const circle = useCircle();
  const path = usePathname();
  const section = sectionOf(path);
  // 開けない人（403 の画面）には、タブも出さない
  const tabs = section === "manage" && circle.admin ? manageTabs.map((t) => ({ href: circle.path(t.sub), label: t.label })) : section === "admin" && me.user.super_admin ? adminTabs : null;
  if (!tabs) return null;
  return (
    <nav className="hidden border-t border-line md:block">
      <div className="mx-auto flex max-w-[1200px] gap-1 px-10">
        {tabs.map((t) => (
          <Link key={t.href} href={t.href} className={`px-3 py-2.5 ${path === t.href ? "border-b-2 border-primary font-medium text-primary" : "text-sub"}`}>
            {t.label}
          </Link>
        ))}
      </div>
    </nav>
  );
}

// スマホ幅：下のタブ
export function BottomTabs() {
  const circle = useCircle();
  const section = sectionOf(usePathname());
  const active = section === "manage" || section === "admin" ? "menu" : section;
  const tabs = [
    { key: "home", href: circle.path(), label: "ホーム" },
    ...(circle.id
      ? [
          { key: "docs", href: circle.path("/documents"), label: "書類" },
          { key: "new", href: circle.path("/documents/new"), label: "作る" },
        ]
      : []),
    { key: "menu", href: "/menu", label: "メニュー" },
  ];
  return (
    <nav className="fixed inset-x-0 bottom-0 flex border-t border-line bg-surface px-2 py-1 md:hidden">
      {tabs.map((b) => (
        <Link key={b.key} href={b.href} className={`flex min-h-11 flex-1 items-center justify-center ${active === b.key ? "font-medium text-primary" : "text-xs text-sub"}`}>
          {b.label}
        </Link>
      ))}
    </nav>
  );
}
