"use client";

import { useEffect } from "react";
import { useRouter, useSearchParams } from "next/navigation";
import ProfileForm from "@/components/ProfileForm";
import { FullPage, Loading, LogoutButton } from "@/components/states";
import { safeReturnTo } from "@/lib/api";
import { SessionProvider, useSession } from "@/lib/session";

// 初回登録。終わったら、ログイン前に開いていた画面（return_to）へ進む。なければ入口の振り分け（/）へ。
function Register() {
  const { me } = useSession();
  const router = useRouter();
  const returnTo = safeReturnTo(useSearchParams().get("return_to"));
  const registered = me.user.registered;
  useEffect(() => {
    if (registered) router.replace(returnTo);
  }, [registered, returnTo, router]);
  if (registered) return <FullPage><Loading /></FullPage>;
  return (
    <main className="flex min-h-screen items-center justify-center p-4 md:py-12">
      <div className="w-full max-w-[600px] space-y-5 rounded-xl border border-line bg-surface p-5 md:px-10 md:py-9">
        <div>
          <h1 className="text-lg font-bold md:text-2xl">はじめに登録します</h1>
          <p className="mt-2 text-sub">ここで入れた内容は、書類の責任者欄や名簿に自動で入ります。</p>
          <p className="mt-1 text-xs text-sub">{me.user.email} でログインしています。<LogoutButton variant="link" /></p>
        </div>
        <ProfileForm me={me} mode="register" onSaved={() => router.replace(returnTo)} />
      </div>
    </main>
  );
}

export default function RegisterScreen() {
  return (
    <SessionProvider allowUnregistered>
      <Register />
    </SessionProvider>
  );
}
