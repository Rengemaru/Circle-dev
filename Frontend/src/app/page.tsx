"use client";

// 入口の振り分け（画面の一覧と流れ 7-3）。開くとすぐ別の画面へ飛ばす。
//   未ログイン → /login、未登録 → /register（どちらも SessionProvider がやる）
//   サークルに入っている → 最後に見たサークルのホーム（なければ1つ目）
//   入っていない全体の管理者 → /admin/circles、入っていない人 → /join
import { useEffect } from "react";
import { useRouter } from "next/navigation";
import { FullPage, Loading } from "@/components/states";
import { getLastCircleId } from "@/lib/lastCircle";
import { SessionProvider, useSession } from "@/lib/session";

function Redirect() {
  const { me } = useSession();
  const router = useRouter();
  useEffect(() => {
    const circle = me.circles.find((c) => c.id === getLastCircleId()) ?? me.circles[0];
    router.replace(circle ? `/circles/${circle.id}` : me.user.super_admin ? "/admin/circles" : "/join");
  }, [me, router]);
  return <FullPage><Loading /></FullPage>;
}

export default function RootPage() {
  return (
    <SessionProvider>
      <Redirect />
    </SessionProvider>
  );
}
