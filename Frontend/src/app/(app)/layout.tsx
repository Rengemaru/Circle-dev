import { Suspense } from "react";
import AppShell from "@/components/AppShell";
import { FullPage, Loading } from "@/components/states";

// ログイン後の画面の枠。本人と今のサークルは表示のときにしか分からないので、Suspense で包む。
export default function AppLayout({ children }: { children: React.ReactNode }) {
  return (
    <Suspense fallback={<FullPage><Loading /></FullPage>}>
      <AppShell>{children}</AppShell>
    </Suspense>
  );
}
