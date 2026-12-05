// 「最後に見たサークル」を画面の側の Cookie に覚える（画面の一覧と流れ 7-3）。
// / を開いたときの行き先と、URL にサークルが入っていない画面（プロフィールなど）のヘッダーに使う。
const NAME = "last_circle_id";

export function getLastCircleId(): string | null {
  if (typeof document === "undefined") return null;
  const found = document.cookie.split("; ").find((c) => c.startsWith(`${NAME}=`));
  return found ? decodeURIComponent(found.slice(NAME.length + 1)) : null;
}

export function setLastCircleId(id: string) {
  document.cookie = `${NAME}=${encodeURIComponent(id)}; path=/; max-age=${60 * 60 * 24 * 365}; samesite=lax`;
}
