import { expect, test } from "@playwright/test";
import { circleIdByName, loginAs, users } from "./helpers";

// 流れ4：部員は管理の画面が 403、ほかのサークルは 404
test("一般の部員は、サークルの管理の画面が「権限がありません」、ほかのサークルは「見つかりません」になる", async ({ page }) => {
  await loginAs(page, users.member);
  const own = await circleIdByName(page, "架空サークルA");
  const other = await circleIdByName(page, "架空サークルB");

  // 自分のサークルの管理の画面（部長・副部長だけ）：画面は「権限がありません」、API は 403
  for (const path of ["members", "officers", "settings", "audit"]) {
    await page.goto(`/circles/${own}/manage/${path}`);
    await expect(page.getByRole("heading", { name: "権限がありません" })).toBeVisible();
  }
  expect((await page.request.get(`/api/v1/circles/${own}/join_requests`)).status()).toBe(403);

  // 全体の管理（全体の管理者だけ）も「権限がありません」
  await page.goto("/admin/circles");
  await expect(page.getByRole("heading", { name: "権限がありません" })).toBeVisible();

  // 入っていないサークル：画面は「見つかりません」、API は 404
  for (const path of ["", "/documents", "/manage/members"]) {
    await page.goto(`/circles/${other}${path}`);
    await expect(page.getByRole("heading", { name: "見つかりません" })).toBeVisible();
  }
  expect((await page.request.get(`/api/v1/circles/${other}`)).status()).toBe(404);
});
