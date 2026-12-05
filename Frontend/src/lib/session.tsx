"use client";

// ログインしている本人（GET /me）を、画面のどこからでも使えるようにする。
// - ログインしていない（401）→ /login?return_to=今の URL へ送る
// - 初回登録がまだ → /register?return_to=今の URL へ送る（allowUnregistered の画面は除く）
// - 停止中 → 「利用が止められています」を出す
import { createContext, useContext, useEffect, type ReactNode } from "react";
import { useRouter } from "next/navigation";
import { ErrorView, FullPage, Loading, Suspended, loginPath } from "@/components/states";
import { useApi } from "./useApi";
import type { Me } from "./types";

type Session = { me: Me; reload: () => void };
const SessionContext = createContext<Session | null>(null);

export function useSession(): Session {
  const session = useContext(SessionContext);
  if (!session) throw new Error("SessionProvider の外で useSession を使っています");
  return session;
}

export function SessionProvider({ children, allowUnregistered = false }: { children: ReactNode; allowUnregistered?: boolean }) {
  const { data: me, error, reload } = useApi<Me>("/me");
  const router = useRouter();
  const needLogin = error?.status === 401;
  const needRegister = !!me && !me.user.registered && !me.user.suspended && !allowUnregistered;

  useEffect(() => {
    if (needLogin) router.replace(loginPath());
    else if (needRegister) router.replace(loginPath().replace(/^\/login/, "/register"));
  }, [needLogin, needRegister, router]);

  if (needLogin || needRegister) return <FullPage><Loading /></FullPage>;
  if (error) return <FullPage><ErrorView error={error} retry={reload} /></FullPage>;
  if (!me) return <FullPage><Loading /></FullPage>;
  if (me.user.suspended) return <FullPage><Suspended /></FullPage>;
  return <SessionContext.Provider value={{ me, reload }}>{children}</SessionContext.Provider>;
}
