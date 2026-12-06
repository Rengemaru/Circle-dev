import type { FullConfig } from "@playwright/test";

// 開発用のサーバー（next dev）は、画面を初めて開いたときにその場で作るので遅い。
// テストの途中で待ちすぎないよう、使う画面を先に1回ずつ開いておく（ID は架空。中身は出なくてよい）。
const dummy = "00000000-0000-4000-8000-000000000000";
const warmUp = [
  "/", "/register", "/join", "/admin/circles",
  `/circles/${dummy}`, `/circles/${dummy}/documents`, `/circles/${dummy}/documents/new`,
  `/circles/${dummy}/manage/members`, `/circles/${dummy}/manage/officers`, `/circles/${dummy}/manage/settings`, `/circles/${dummy}/manage/audit`,
  `/documents/${dummy}/edit`, `/documents/${dummy}/confirm`, `/documents/${dummy}/history`,
];

// テストを始める前に、画面（Next.js）と API（Rails）が返事をするまで待つ。
export default async function globalSetup(config: FullConfig) {
  const baseURL = config.projects[0].use.baseURL ?? "http://localhost:3000";
  const deadline = Date.now() + 180_000;
  for (const path of ["/login", "/api/v1/auth/dev_users"]) {
    for (;;) {
      const ok = await fetch(new URL(path, baseURL)).then((r) => r.ok, () => false);
      if (ok) break;
      if (Date.now() > deadline) throw new Error(`${baseURL}${path} が返事をしません。画面と API が立ち上がっているかを確かめてください`);
      await new Promise((resolve) => setTimeout(resolve, 2000));
    }
  }
  for (const path of warmUp) await fetch(new URL(path, baseURL)).catch(() => undefined);
}
