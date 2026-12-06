import { expect, test } from "@playwright/test";
import { loginAs, myCircleId, users } from "./helpers";

// 流れ5：全体の管理者がサークルを止める → 部員は読むだけになる
// ほかの流れとぶつからないよう、止めるのは通しのテスト専用の「架空サークルD」（Backend/db/seeds/e2e.rb）。
test("全体の管理者がサークルを止めると、そのサークルの部員は読むだけになる", async ({ page }) => {
  await loginAs(page, users.superAdmin);
  await page.goto("/admin/circles");
  const row = page.getByRole("row", { name: /架空サークルD/ });
  await row.getByRole("button", { name: "止める" }).click();
  const dialog = page.getByRole("dialog", { name: "架空サークルDを止めますか" });
  await dialog.getByRole("textbox", { name: "操作した人の名前" }).fill("架空 執行部員");
  await dialog.getByRole("button", { name: "止める" }).click();
  await expect(dialog).toBeHidden();
  await expect(row.getByRole("button", { name: "再開する" })).toBeVisible();

  // 部員：ホームに「止まっています」が出て、新しく作れない
  await loginAs(page, users.stopper);
  const circle = await myCircleId(page, "架空サークルD");
  await expect(page).toHaveURL(new RegExp(`/circles/${circle}$`));
  await expect(page.getByText(/このサークルは止まっています/).first()).toBeVisible();

  await page.goto(`/circles/${circle}/documents/new`);
  await expect(page.getByText("このサークルは止まっているので、新しく作れません。")).toBeVisible();
  const create = page.getByRole("button", { name: /^(作る|行事を選んで作る)$/ });
  await expect(create.first()).toBeVisible();
  for (const button of await create.all()) await expect(button).toBeDisabled();

  // API も書き込みを断る（403 circle_suspended）。読むことはできる
  const response = await page.request.post(`/api/v1/circles/${circle}/documents`, {
    data: { kind: "event_application" },
    headers: { Origin: new URL(page.url()).origin },
  });
  expect(response.status()).toBe(403);
  expect((await response.json()).error.code).toBe("circle_suspended");
  expect((await page.request.get(`/api/v1/circles/${circle}/documents`)).status()).toBe(200);
});
