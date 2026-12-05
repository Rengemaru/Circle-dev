"use client";

import Link from "next/link";
import type { ReactNode } from "react";
import { CircleProvider } from "@/lib/circle";
import { SessionProvider, useSession } from "@/lib/session";
import { personName } from "@/lib/format";
import { BottomTabs, CircleSwitcher, HeaderNav, SubTabs } from "./Shell";
import { LogoutButton } from "./states";

// ナビつきの枠。ログイン後の画面はすべてこの中に入る。
// PC 幅は上のヘッダー、スマホ幅は下のタブにナビを置く。
// 本人（GET /me）と今のサークルをここで読み、中の画面とナビに配る。
export default function AppShell({ children }: { children: ReactNode }) {
  return (
    <SessionProvider>
      <CircleProvider>
        <Frame>{children}</Frame>
      </CircleProvider>
    </SessionProvider>
  );
}

function Frame({ children }: { children: ReactNode }) {
  const { me } = useSession();
  return (
    <div className="flex min-h-screen flex-col">
      <header className="border-b border-line bg-surface">
        <div className="flex items-center gap-4 px-4 py-1 md:gap-6 md:px-10 md:py-2.5">
          <Link href="/" className="flex min-h-11 items-center text-[15px] font-bold md:min-h-0">サークル書類</Link>
          <div className="hidden md:block"><CircleSwitcher /></div>
          <HeaderNav />
          <div className="flex-1" />
          <Link href="/profile" className="hidden md:inline">{personName(me.user.name)}</Link>
          <span className="hidden md:inline"><LogoutButton variant="link" /></span>
          <div className="md:hidden"><CircleSwitcher /></div>
        </div>
        <SubTabs />
      </header>

      <main className="mx-auto w-full max-w-[1200px] flex-1 space-y-4 px-4 py-5 pb-24 md:space-y-6 md:px-10 md:py-8">{children}</main>

      <BottomTabs />
    </div>
  );
}
