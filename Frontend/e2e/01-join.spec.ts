import { expect, test } from "@playwright/test";
import { loginAs, users } from "./helpers";

// 流れ1：開発用ログイン → 初回登録 → 入部申請 → 部長が受理
test("初めての人が登録して入部申請し、部長が受理するとサークルのホームが出る", async ({ page }) => {
  // 初めての人：開発用のログインで入ると、初回登録の画面へ進む
  await loginAs(page, users.newcomer);
  await expect(page).toHaveURL(/\/register/);
  await expect(page.getByRole("heading", { name: "はじめに登録します" })).toBeVisible();
  await expect(page.getByRole("main")).toContainText(/学生番号（メールアドレスから自動で入ります）\s*9900201/); // 学生番号はメールアドレスから自動で入る

  await page.getByRole("textbox", { name: "氏名", exact: true }).fill("架空 新入生");
  await page.getByRole("textbox", { name: "電話番号", exact: true }).fill("000-0000-0201");
  await page.getByRole("textbox", { name: "卒業予定の年度（西暦）" }).fill("2030");
  await page.getByRole("radio", { name: /^残す/ }).check();
  await page.getByRole("button", { name: "登録する" }).click();

  // どのサークルにも入っていないので、入部申請の画面へ
  await expect(page).toHaveURL(/\/join/);
  const row = page.getByRole("row", { name: /架空サークルA/ });
  await row.getByRole("button", { name: "申請する" }).click();
  await expect(row.getByText("申請中")).toBeVisible();

  // 部長：部員の管理で受理する
  await loginAs(page, users.president);
  await page.getByRole("navigation").getByRole("link", { name: "サークルの管理" }).click();
  await expect(page.getByRole("heading", { name: "部員の管理" })).toBeVisible();
  const request = page.getByRole("row", { name: /架空 新入生/ }).filter({ has: page.getByRole("button", { name: "受理" }) });
  await request.getByRole("button", { name: "受理" }).click();
  await expect(page.getByRole("row", { name: /架空 新入生/ }).filter({ hasText: "受理" }).first()).toBeVisible();

  // 初めての人：もう一度入ると、架空サークルA のホームが出る
  await loginAs(page, users.newcomer);
  await expect(page).toHaveURL(/\/circles\/[0-9a-f-]{36}$/);
  await expect(page.getByText("架空サークルA").first()).toBeVisible();
});
