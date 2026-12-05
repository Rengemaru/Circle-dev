"use client";

// 今見ているサークル。
// - URL に :circle_id がある画面（/circles/:circle_id/...）は、その番号のサークル。GET /circles/:circle_id で確かめる
//   （部員でなければ API が 404 を返す。全体の管理者は、入っていないサークルも開ける）
// - 書類の画面（/documents/:id/...）は、書類の circle_id のサークル。書類を読んだ画面が useDocumentCircle で知らせる
// - URL にない画面（プロフィール、メニュー、全体の管理）は、最後に見たサークル。なければ入っているサークルの1つ目
import { createContext, useContext, useEffect, useState, type ReactNode } from "react";
import { useParams, usePathname } from "next/navigation";
import type { ApiError } from "./api";
import { getLastCircleId, setLastCircleId } from "./lastCircle";
import { useSession } from "./session";
import type { Circle } from "./types";
import { useApi } from "./useApi";

type CurrentCircle = {
  id: string | null; // 今のサークル。どこにも入っていない人は null
  name: string | null;
  admin: boolean; // 部長・副部長か、全体の管理者
  circle?: Circle; // URL にある画面で、読めたとき
  loading: boolean;
  error?: ApiError;
  reload: () => void;
  path: (sub?: string) => string; // このサークルの中の画面の URL。サークルがなければ /
};

const CircleContext = createContext<CurrentCircle | null>(null);
const DocumentCircleContext = createContext<((value: { path: string; id: string }) => void) | null>(null);

export function useCircle(): CurrentCircle {
  const value = useContext(CircleContext);
  if (!value) throw new Error("CircleProvider の外で useCircle を使っています");
  return value;
}

// 書類の画面から、その書類のサークルを知らせる（ヘッダーのサークルとナビを書類のサークルにする）。
// 知らせた画面の URL と組で覚えるので、別の画面へ移ると元に戻る。
export function useDocumentCircle(circleId: string | null | undefined) {
  const set = useContext(DocumentCircleContext);
  const pathname = usePathname();
  useEffect(() => {
    if (set && circleId) set({ path: pathname, id: circleId });
  }, [set, circleId, pathname]);
}

export function CircleProvider({ children }: { children: ReactNode }) {
  const { me } = useSession();
  const params = useParams<{ circle_id?: string }>();
  const pathname = usePathname();
  const [fromDocument, setFromDocument] = useState<{ path: string; id: string } | null>(null);
  // URL にサークルがあればそれ。なければ、この画面で書類が知らせたサークル。
  const urlId = params.circle_id ?? (fromDocument?.path === pathname ? fromDocument.id : null);
  const { data, error, loading, reload } = useApi<{ circle: Circle }>(urlId ? `/circles/${urlId}` : null);

  const last = getLastCircleId();
  const fallback = me.circles.find((c) => c.id === last) ?? me.circles[0];
  // URL のサークルが開けなかったとき（404 など）は、ナビには入っているサークルを出す。
  const id = (urlId && !error ? urlId : null) ?? fallback?.id ?? null;
  const mine = me.circles.find((c) => c.id === id);

  useEffect(() => {
    if (urlId && data) setLastCircleId(urlId);
  }, [urlId, data]);

  const value: CurrentCircle = {
    id,
    name: (id === urlId ? data?.circle.name : null) ?? mine?.name ?? null,
    admin: id !== null && (me.user.super_admin || !!mine?.admin),
    circle: data?.circle,
    loading,
    error,
    reload,
    path: (sub = "") => (id ? `/circles/${id}${sub}` : "/"),
  };
  return (
    <DocumentCircleContext.Provider value={setFromDocument}>
      <CircleContext.Provider value={value}>{children}</CircleContext.Provider>
    </DocumentCircleContext.Provider>
  );
}
