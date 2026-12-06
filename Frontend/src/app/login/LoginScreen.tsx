"use client";

import { useEffect, useState } from "react";
import { useRouter, useSearchParams } from "next/navigation";
import { FormError } from "@/components/states";
import { Callout, Note, TextField, buttonClass } from "@/components/ui";
import { api, asApiError, safeReturnTo, type ApiError } from "@/lib/api";
import { rolesText } from "@/lib/format";
import type { DevUser, Me } from "@/lib/types";

// Microsoft のログインから失敗して戻ってきたとき（/login?error=...）の文。
const loginErrors: Record<string, string> = {
  domain_not_allowed: "大学のアカウント（@fukuyama-u.ac.jp）でログインしてください。",
  tenant_not_allowed: "大学のアカウント（@fukuyama-u.ac.jp）でログインしてください。",
  student_id_taken: "この学生番号は、すでにほかのアカウントで登録されています。執行部に聞いてください。",
};

// 開発用のログイン口は、開発のときだけ出す（本番のビルドでは出ない。Rails の側にも口がない）。
const showDevLogin = process.env.NODE_ENV !== "production";

// 開発用のログインで、その人がどんな立場かを1行で出す（例：「部長・架空サークルA」）。
function devUserLabel(u: DevUser) {
  if (u.super_admin) return "全体の管理者";
  if (u.suspended) return "停止中";
  if (!u.registered) return "初回登録がまだ";
  const circles = u.circles.map((c) => `${rolesText(c.roles)}・${c.name}`).join("、");
  if (circles) return circles;
  return u.student_id ? "無所属" : "学生番号なし（教職員など）";
}

export default function LoginScreen() {
  const search = useSearchParams();
  const router = useRouter();
  const returnTo = safeReturnTo(search.get("return_to"));
  const errorCode = search.get("error");
  const [email, setEmail] = useState("");
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState<ApiError | null>(null);
  // 選べる利用者は API（GET /auth/dev_users。開発とテストだけにある口）から読む。DB の利用者がそのまま並ぶ。
  const [devUsers, setDevUsers] = useState<DevUser[] | null>(null);
  const [devError, setDevError] = useState<ApiError | null>(null);

  // 入ったあとの行き先。初回登録がまだなら、先に登録へ（戻り先は持っていく）。
  const enter = (me: Me, to: string) => {
    const query = to === "/" ? "" : `?return_to=${encodeURIComponent(to)}`;
    router.replace(me.user.registered || me.user.suspended ? to : `/register${query}`);
  };

  // すでにログインしている人は、そのまま進める。
  useEffect(() => {
    api<Me>("GET", "/me").then((me) => enter(me, returnTo), () => undefined);
    if (showDevLogin) api<{ users: DevUser[] }>("GET", "/auth/dev_users").then((r) => setDevUsers(r.users), (e) => setDevError(asApiError(e)));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const devLogin = async (address: string) => {
    setBusy(true);
    setError(null);
    try {
      const me = await api<Me & { return_to: string }>("POST", "/auth/dev_login", { email: address, return_to: returnTo });
      enter(me, safeReturnTo(me.return_to));
    } catch (e) {
      setError(asApiError(e));
      setBusy(false);
    }
  };

  const microsoft = `/api/v1/auth/login${returnTo === "/" ? "" : `?return_to=${encodeURIComponent(returnTo)}`}`;
  return (
    <main className="flex min-h-screen items-center justify-center p-5">
      <div className="w-full max-w-[440px] space-y-4 rounded-xl border border-line bg-surface p-7 text-center md:p-10">
        <h1 className="text-lg font-bold md:text-2xl">サークル書類管理システム</h1>
        <p className="text-sub">学生課に出す書類を、様式どおりの PDF で作ります。</p>
        {errorCode && <Callout tone="danger" role="alert">{loginErrors[errorCode] ?? "ログインできませんでした。もう一度試してください。"}</Callout>}
        {/* Rails の口へ進む（Next.js の画面ではない）ので、Link ではなく a を使う */}
        <div className="pt-2"><a href={microsoft} className={buttonClass("primary", true)}>Microsoft アカウントでログイン</a></div>
        <Note>大学のアカウント（@fukuyama-u.ac.jp）だけ使えます。</Note>

        {showDevLogin && (
          <section className="space-y-2 border-t border-line pt-4 text-left">
            <h2 className="font-bold">開発用のログイン</h2>
            <Note>開発のときだけ出ます。架空の利用者を選ぶと、その人で入れます。</Note>
            <FormError error={error} />
            <FormError error={devError} />
            {!devUsers && !devError && <Note>利用者の一覧を読み込んでいます…</Note>}
            <ul className="space-y-1.5">
              {devUsers?.map((u) => (
                <li key={u.email}>
                  <button type="button" disabled={busy} onClick={() => devLogin(u.email)} className="flex min-h-11 w-full flex-col justify-center rounded-md border border-line px-3 py-1.5 text-left disabled:opacity-50">
                    <span className="font-medium">{devUserLabel(u)}</span>
                    <span className="text-xs text-sub">{u.name ?? "（氏名なし）"} ・ {u.email}</span>
                  </button>
                </li>
              ))}
            </ul>
            <form className="flex items-end gap-2 pt-1" onSubmit={(e) => { e.preventDefault(); if (email) devLogin(email); }}>
              <TextField label="ほかの架空のアドレスで入る（@example.com）" value={email} onChange={setEmail} type="email" className="flex-1" placeholder="x9900201@example.com" />
              <button type="submit" disabled={busy || !email} className={`${buttonClass("secondary")} disabled:opacity-50`}>入る</button>
            </form>
          </section>
        )}
      </div>
    </main>
  );
}
