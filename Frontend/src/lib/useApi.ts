"use client";

import { useCallback, useEffect, useState } from "react";
import { api, asApiError, type ApiError } from "./api";

// API から読む（GET）。画面はこの返事の3つの状態を出し分ける：
//   loading … 読み込み中／error … 失敗（404・403・通信の失敗など）／data … 読めた
// path が null のときは何も読まない。reload() で読み直す（読み直しの間は、前の内容を出したままにする）。
// keepPrevious を付けると、path が変わった直後も前の内容を返す（検索のたびに一覧が消えないように）。
export function useApi<T>(path: string | null, { keepPrevious = false }: { keepPrevious?: boolean } = {}) {
  const [state, setState] = useState<{ path: string | null; data?: T; error?: ApiError }>({ path: null });
  const [tick, setTick] = useState(0);

  useEffect(() => {
    if (path === null) return;
    let alive = true;
    api<T>("GET", path).then(
      (data) => { if (alive) setState({ path, data }); },
      (error) => { if (alive) setState({ path, error: asApiError(error) }); },
    );
    return () => { alive = false; };
  }, [path, tick]);

  const reload = useCallback(() => setTick((t) => t + 1), []);
  const same = state.path === path;
  const data = path !== null && (same || keepPrevious) ? state.data : undefined;
  const error = same ? state.error : undefined;
  return { data, error, loading: path !== null && !data && !error, reload };
}
