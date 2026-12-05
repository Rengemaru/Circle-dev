"use client";

// 今見ているサークル。
// - URL に :circle_id がある画面（/circles/:circle_id/...）は、その番号のサークル。GET /circles/:circle_id で確かめる
//   （部員でなければ API が 404 を返す。全体の管理者は、入っていないサークルも開ける）
// - URL にない画面（プロフィール、メニュー、書類、全体の管理）は、最後に見たサークル。なければ入っているサークルの1つ目
import { createContext, useContext, useEffect, type ReactNode } from "react";
import { useParams } from "next/navigation";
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

export function useCircle(): CurrentCircle {
  const value = useContext(CircleContext);
  if (!value) throw new Error("CircleProvider の外で useCircle を使っています");
  return value;
}

export function CircleProvider({ children }: { children: ReactNode }) {
  const { me } = useSession();
  const params = useParams<{ circle_id?: string }>();
  const urlId = params.circle_id ?? null;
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
  return <CircleContext.Provider value={value}>{children}</CircleContext.Provider>;
}
