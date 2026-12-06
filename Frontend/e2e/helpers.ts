import { expect, type Page } from "@playwright/test";

// 通しのテストで使う架空の利用者（Backend/db/seeds.rb と Backend/db/seeds/e2e.rb）。すべて架空。
export const users = {
  superAdmin: "kanri@example.com",
  president: "x9900101@example.com",
  member: "x9900103@example.com",
  stopper: "x9900107@example.com", // 流れ5のための「架空サークルD」の部員
  // 流れ1で初めてログインする人。DB にはまだいない（ログインすると作られる）
  newcomer: "x9900201@example.com",
} as const;

// 開発用のログイン（ログイン画面の「開発用のログイン」）で、その人として入る。
// 一覧にいる人はボタンを押し、いない人（初めての人）は下のアドレス欄から入る。
export async function loginAs(page: Page, email: string) {
  // 前の人の画面の通信が、クッキーを消した後に返ってきてログイン状態を戻さないよう、先に空のページへ移る
  await page.goto("about:blank");
  await page.context().clearCookies();
  await page.goto("/login");
  await expect(page.getByRole("heading", { name: "開発用のログイン" })).toBeVisible();
  await expect(page.getByText("利用者の一覧を読み込んでいます…")).toBeHidden();
  const button = page.getByRole("button", { name: email });
  if (await button.count()) {
    await button.click();
  } else {
    await page.getByLabel("ほかの架空のアドレスで入る（@example.com）").fill(email);
    await page.getByRole("button", { name: "入る", exact: true }).click();
  }
  await expect(page).not.toHaveURL(/\/login/);
}

// サークルの ID（UUID）を名前から引く（GET /api/v1/circles。入部申請のための一覧で、ログインしていれば誰でも読める。止まっているサークルは出ない）。
export async function circleIdByName(page: Page, name: string): Promise<string> {
  const response = await page.request.get(`/api/v1/circles?q=${encodeURIComponent(name)}`);
  expect(response.ok()).toBeTruthy();
  const { circles } = (await response.json()) as { circles: { id: string; name: string }[] };
  const circle = circles.find((c) => c.name === name);
  if (!circle) throw new Error(`サークル「${name}」が見つかりません。DB を入れ直したかを確かめてください（README.md の「通しのテスト」）`);
  return circle.id;
}

// 自分が入っているサークルの ID を名前から引く（GET /api/v1/me。止まっているサークルも入る）。
export async function myCircleId(page: Page, name: string): Promise<string> {
  const response = await page.request.get("/api/v1/me");
  expect(response.ok()).toBeTruthy();
  const { circles } = (await response.json()) as { circles: { id: string; name: string }[] };
  const circle = circles.find((c) => c.name === name);
  if (!circle) throw new Error(`自分の入っているサークルに「${name}」がありません`);
  return circle.id;
}
