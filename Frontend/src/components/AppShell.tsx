import Link from "next/link";
import { Suspense, type ReactNode } from "react";
import { BottomTabs, BottomTabsView, HeaderNav, HeaderNavView, SubTabs } from "./Shell";
import { getCircle, getMe, isCircleAdmin } from "@/lib/mock";

// ナビつきの枠。ログイン後の画面はすべてこの中に入る。
// PC 幅は上のヘッダー、スマホ幅は下のタブにナビを置く。
export default function AppShell({ children }: { children: ReactNode }) {
  const me = getMe();
  const role = { circleAdmin: isCircleAdmin(), superAdmin: me.superAdmin };
  const switcher = (
    <button type="button" className="flex min-h-11 items-center gap-2 rounded-md border border-line px-3 py-1 md:min-h-0 md:py-1.5">
      <span className="font-medium">{getCircle().name}</span>
      <span className="text-xs text-sub">切り替え</span>
    </button>
  );
  return (
    <div className="flex min-h-screen flex-col">
      <header className="border-b border-line bg-surface">
        <div className="flex items-center gap-6 px-4 py-1 md:px-10 md:py-2.5">
          <Link href="/" className="flex min-h-11 items-center text-[15px] font-bold md:min-h-0">サークル書類</Link>
          <div className="hidden md:block">{switcher}</div>
          <Suspense fallback={<HeaderNavView path="" {...role} />}>
            <HeaderNav {...role} />
          </Suspense>
          <div className="flex-1" />
          <span className="hidden md:inline">{me.name}</span>
          <div className="md:hidden">{switcher}</div>
        </div>
        <Suspense fallback={null}>
          <SubTabs />
        </Suspense>
      </header>

      <main className="mx-auto w-full max-w-[1200px] flex-1 space-y-4 px-4 py-5 pb-24 md:space-y-6 md:px-10 md:py-8">{children}</main>

      <Suspense fallback={<BottomTabsView path="" />}>
        <BottomTabs />
      </Suspense>
    </div>
  );
}
