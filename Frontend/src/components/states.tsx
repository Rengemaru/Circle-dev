"use client";

// 読み込み中・0件・失敗の出し方を、ここ1か所にまとめる。
//   読み込み中 … <Loading />
//   0件       … <Empty>…</Empty>（一覧は DataList の empty でもよい）
//   失敗      … <ErrorView error={error} retry={reload} />。404・403・停止中・通信の失敗で画面を分ける
//   操作の失敗 … <FormError error={error} />（ボタンの近くに出す。入力欄ごとの理由は fieldErrors で欄の下に出す）
import type { ReactNode } from "react";
import { api, detailMessage, type ApiError } from "@/lib/api";
import AutoFieldErrors from "./documents/AutoFieldErrors";
import { Button, buttonClass } from "./ui";

export function Loading({ label = "読み込んでいます…" }: { label?: string }) {
  return <p role="status" className="py-6 text-center text-sub">{label}</p>;
}

export function FullPage({ children }: { children: ReactNode }) {
  return <main className="flex min-h-screen items-center justify-center p-5">{children}</main>;
}

export function Empty({ children }: { children: ReactNode }) {
  return <div className="rounded-[10px] border border-line bg-surface px-4 py-6 text-center text-sub">{children}</div>;
}

// 画面の真ん中に出す「困ったとき」の箱（404・403・停止中・通信の失敗）。
export function Problem({ title, children, actions }: { title: string; children?: ReactNode; actions?: ReactNode }) {
  return (
    <div className="mx-auto w-full max-w-[520px] space-y-3 rounded-xl border border-line bg-surface p-6 text-center md:p-8">
      <h1 className="text-lg font-bold">{title}</h1>
      {children && <div className="space-y-1 text-sub">{children}</div>}
      {actions && <div className="flex flex-wrap justify-center gap-2 pt-2">{actions}</div>}
    </div>
  );
}

const home = <Button variant="secondary" href="/">ホームへ</Button>;

export async function logout() {
  await api("DELETE", "/session").catch(() => undefined);
  // 画面が覚えている本人の情報ごと捨てるため、ページを読み込み直してログイン画面へ行く。
  // eslint-disable-next-line @next/next/no-location-assign-relative-destination
  window.location.assign("/login");
}

export function LogoutButton({ variant = "secondary" }: { variant?: "secondary" | "link" }) {
  return <button type="button" className={buttonClass(variant)} onClick={logout}>ログアウト</button>;
}

export function NotFound() {
  return <Problem title="見つかりません" actions={home}><p>このページはないか、見られる人が限られています。</p><p>URL が正しいかを確かめてください。</p></Problem>;
}

export function Forbidden({ children }: { children?: ReactNode }) {
  return <Problem title="権限がありません" actions={home}>{children ?? <p>この操作の権限がありません。</p>}</Problem>;
}

export function Suspended() {
  return (
    <Problem title="利用が止められています" actions={<LogoutButton />}>
      <p>このアカウントは、全体の管理者（執行部）が止めています。</p>
      <p>心当たりがないときは、執行部に聞いてください。</p>
    </Problem>
  );
}

export function loginPath() {
  const here = window.location.pathname + window.location.search + window.location.hash;
  return here === "/" ? "/login" : `/login?return_to=${encodeURIComponent(here)}`;
}

// 読み込みの失敗を、理由ごとの画面にする。
export function ErrorView({ error, retry }: { error: ApiError; retry?: () => void }) {
  const again = retry && <Button onClick={retry}>もう一度試す</Button>;
  if (error.status === 404) return <NotFound />;
  if (error.status === 403 && error.code === "suspended") return <Suspended />;
  if (error.status === 403) return <Forbidden><p>{error.message}</p></Forbidden>;
  if (error.status === 401) {
    return (
      <Problem title="ログインが切れました" actions={<Button onClick={() => window.location.assign(loginPath())}>ログインする</Button>}>
        <p>もう一度ログインすると、この画面に戻ります。</p>
      </Problem>
    );
  }
  if (error.status === 0) return <Problem title="通信に失敗しました" actions={again}><p>つながっているかを確かめて、もう一度試してください。</p></Problem>;
  return <Problem title="うまくいきませんでした" actions={<>{again}{home}</>}><p>{error.message}</p></Problem>;
}

// 操作（保存・受理など）の失敗。入力欄に結び付かない理由も並べる。
// 自動で入る欄の理由（details の auto: true。書類の確定など）は、直し方と一緒に AutoFieldErrors で別に出す。
export function FormError({ error, fields = [] }: { error: ApiError | null | undefined; fields?: string[] }) {
  if (!error) return null;
  const others = error.details.filter((d) => !fields.includes(d.field) && !d.auto);
  const autos = error.details.filter((d) => d.auto);
  return (
    <>
      <div role="alert" className="rounded-lg bg-danger-soft px-4 py-3 text-danger">
        <p>{error.message}</p>
        {others.length > 0 && (
          <ul className="mt-1 list-disc pl-5">
            {others.map((d, i) => <li key={`${d.field}${d.code}${i}`}>{detailMessage(d)}</li>)}
          </ul>
        )}
      </div>
      {autos.length > 0 && <div className="mt-2"><AutoFieldErrors details={autos} /></div>}
    </>
  );
}
