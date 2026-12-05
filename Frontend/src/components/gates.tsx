"use client";

// 画面を開ける人を確かめる枠（403 と 404 を分ける。画面の一覧と流れ 7-1 の決定5）。
// 最後に決めるのは API（部員でなければ 404、管理者でなければ 403）。ここは、画面が先に分かる分を出す。
import type { ReactNode } from "react";
import { useCircle } from "@/lib/circle";
import { useSession } from "@/lib/session";
import { ErrorView, Forbidden, Loading } from "./states";
import { Callout } from "./ui";

// /circles/:circle_id/... … そのサークルの部員（と全体の管理者）だけ。ほかの人には 404。
export function CircleGate({ children }: { children: ReactNode }) {
  const circle = useCircle();
  if (circle.error) return <ErrorView error={circle.error} retry={circle.reload} />;
  if (circle.loading || !circle.circle) return <Loading />;
  return (
    <>
      {circle.circle.status === "inactive" && (
        <Callout>このサークルは止まっています。見ることと PDF を出すことはできますが、作る・直す・受理などはできません。再開できるのは全体の管理者（執行部）です。</Callout>
      )}
      {children}
    </>
  );
}

// /circles/:circle_id/manage/... … 部長・副部長（と全体の管理者）だけ。一般の部員には 403。
export function AdminGate({ children }: { children: ReactNode }) {
  const circle = useCircle();
  if (!circle.admin) return <Forbidden><p>このページは部長・副部長だけが開けます。</p></Forbidden>;
  return <>{children}</>;
}

// /admin/... … 全体の管理者だけ。
export function SuperAdminGate({ children }: { children: ReactNode }) {
  const { me } = useSession();
  if (!me.user.super_admin) return <Forbidden><p>このページは全体の管理者（執行部）だけが開けます。</p></Forbidden>;
  return <>{children}</>;
}
