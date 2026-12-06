import { expect, test, type Page } from "@playwright/test";
import { loginAs, users } from "./helpers";

// 流れ2：部員が行事の申請を作る → 書く → 保存 → 確定 → PDF が開ける
// 流れ3：部長が確定を取り消す → 版に戻す
// 流れ3は流れ2で作った書類を使うので、この2つは1つの組にして順に動かす（前が失敗したら後は動かさない）。
test.describe.configure({ mode: "serial" });

const firstName = "架空 春の交流会";
const secondName = "架空 春の交流会（直し）";
let documentPath = "";

// 書類の入力の欄。欄の名前のすぐ後ろが「●（入力もれ）」「空白」「字数」「終わり」の欄だけを選ぶ（「場所」と「場所の電話番号」を分ける）
const field = (page: Page, label: string) => page.getByLabel(new RegExp(`^${label}(●|\\s|\\d|$)`));
const choice = (page: Page, option: string) => page.getByRole("radio", { name: option, exact: true });

async function waitAutosaved(page: Page) {
  await expect(page.getByText(/自動保存ずみ/).first()).toBeVisible();
}

test("流れ2：部員が行事の申請を書いて保存し、確定すると PDF が開ける", async ({ page }) => {
  await loginAs(page, users.member);
  await page.getByRole("navigation").getByRole("link", { name: "新しく作る" }).click();
  await expect(page.getByRole("heading", { name: "新しく作る" })).toBeVisible();
  const kind = page.locator("section").filter({ has: page.getByRole("heading", { name: "行事の申請", exact: true }) });
  await kind.getByRole("button", { name: "作る" }).click();

  // 入力：確定に要る欄（入力もれになる欄）を全部書く
  await expect(page).toHaveURL(/\/documents\/[0-9a-f-]{36}\/edit$/);
  documentPath = new URL(page.url()).pathname.replace(/\/edit$/, "");
  await choice(page, "学内").check();
  await choice(page, "行事").check();
  await field(page, "行事名").fill(firstName);
  await field(page, "目的").fill("部員どうしの交流のため（架空）");
  await field(page, "開始日時").fill("2027-05-15T13:00");
  await field(page, "終了日時").fill("2027-05-15T17:30");
  await field(page, "場所").fill("架空キャンパス 1号館 101教室");
  await choice(page, "日帰り").check();
  await choice(page, "使わない").check();
  // 使用責任者は自分（部員）が最初から入る。学部・学科は対応表の書類用の短い名前（「学部」「学科」を付けない。TASK_22）で、
  // 直さずにそのまま保存・確定できる
  await expect(field(page, "使用責任者の学部")).toHaveValue("架空開発");
  await expect(field(page, "使用責任者の学科")).toHaveValue("架空テスト");
  await waitAutosaved(page);

  // 保存：版 1 ができる
  await page.getByRole("button", { name: "保存", exact: true }).first().click();
  const saveDialog = page.getByRole("dialog", { name: "保存しますか" });
  await saveDialog.getByRole("textbox").fill("最初の保存");
  await saveDialog.getByRole("button", { name: "保存する" }).click();
  await expect(page.getByText("版 1 として保存しました。")).toBeVisible();

  // 行事名を直してから確定する（確定は版 2）
  await field(page, "行事名").fill(secondName);
  await waitAutosaved(page);
  await page.getByRole("button", { name: "確認へ進む" }).first().click();
  await expect(page).toHaveURL(new RegExp(`${documentPath}/confirm$`));
  await expect(page.getByRole("heading", { name: "確認して確定" })).toBeVisible();
  await expect(page.getByText(/入力もれが \d+ つあります/)).toHaveCount(0);
  await page.getByRole("button", { name: "確定する" }).click();
  await page.getByRole("dialog", { name: "確定しますか" }).getByRole("button", { name: "確定する" }).click();
  await expect(page.getByText("確定しました。")).toBeVisible();
  await expect(page.getByText("確定ずみ").first()).toBeVisible();

  // PDF を開く：新しいタブが開き、API が PDF を返す。
  // （テストのブラウザ（中身を出さない Chromium）は PDF を画面に出せないので、タブの中身までは見ない）
  const [popup, pdf] = await Promise.all([
    page.waitForEvent("popup"),
    page.waitForResponse((r) => r.url().includes(`${documentPath.replace("/documents/", "/api/v1/documents/")}/pdf`)),
    page.getByRole("button", { name: "PDF を開く" }).click(),
  ]);
  expect(pdf.status()).toBe(200);
  expect(pdf.headers()["content-type"]).toContain("application/pdf");
  expect((await pdf.body()).subarray(0, 5).toString()).toBe("%PDF-");
  await expect(page.getByText(/PDF を作れませんでした|通信に失敗しました/)).toHaveCount(0);
  await popup.close();
});

test("流れ3：部長が確定を取り消し、版 1 に戻す", async ({ page }) => {
  expect(documentPath, "流れ2で書類ができていない").not.toBe("");
  await loginAs(page, users.president);

  // 確定を取り消す：同じ内容で保存の版（版 3）が増え、また直せる
  await page.goto(`${documentPath}/confirm`);
  await expect(page.getByText("確定ずみ").first()).toBeVisible();
  await page.getByRole("button", { name: "確定を取り消す" }).click();
  const dialog = page.getByRole("dialog", { name: "確定を取り消しますか" });
  await dialog.getByRole("textbox").fill("直すため");
  await dialog.getByRole("button", { name: "確定を取り消す" }).click();
  await expect(page.getByText("確定を取り消しました。また直せます。")).toBeVisible();

  // 履歴：版 1 を選んで戻す（版 4 ができる）
  await page.goto(`${documentPath}/history`);
  await expect(page.getByRole("heading", { name: "履歴" })).toBeVisible();
  await expect(page.getByRole("button", { name: /^版 3/ })).toBeVisible();
  await page.getByRole("button", { name: /^版 1/ }).click();
  await page.getByRole("button", { name: "版 1 に戻す" }).click();
  await page.getByRole("dialog", { name: "版 1 に戻しますか" }).getByRole("button", { name: "戻す" }).click();
  await expect(page.getByText("版 1 に戻しました（版 4 ができました）。")).toBeVisible();

  // 入力の画面：行事名が版 1 のものに戻っている
  await page.goto(`${documentPath}/edit`);
  await expect(field(page, "行事名")).toHaveValue(firstName);
  await expect(page.getByText("版 4 から開いています")).toBeVisible();
});

test("流れ3b：部員が行事の申請を複製すると、日付が空の下書きになる（場所はそのまま）", async ({ page }) => {
  expect(documentPath, "流れ2で書類ができていない").not.toBe("");
  await loginAs(page, users.member);

  await page.goto(`${documentPath}/confirm`);
  await page.getByRole("button", { name: "複製する" }).click();
  const dialog = page.getByRole("dialog", { name: "複製しますか" });
  await expect(dialog.getByText(/日付は空になります/)).toBeVisible();
  await dialog.getByRole("button", { name: "複製する" }).click();

  // 新しい書類の入力画面へ移り、日付を空にしたことが分かる
  await expect(page).toHaveURL(/\/documents\/[0-9a-f-]{36}\/edit\?duplicated=1$/);
  expect(new URL(page.url()).pathname).not.toBe(`${documentPath}/edit`);
  const notice = page.getByRole("status").filter({ hasText: "複製しました。日付は空にしました" });
  await expect(notice).toBeVisible();
  await expect(notice.getByRole("link", { name: "いつ・どこで：開始日時" })).toBeVisible();
  await expect(notice.getByRole("link", { name: "提出：提出日" })).toBeVisible();
  await expect(field(page, "開始日時")).toHaveValue("");
  await expect(field(page, "終了日時")).toHaveValue("");
  await expect(field(page, "提出日")).toHaveValue("");
  await expect(field(page, "行事名")).toHaveValue(firstName);
  await expect(field(page, "場所")).toHaveValue("架空キャンパス 1号館 101教室");

  // 確認の画面：空の日付は入力もれで、確定できない
  await page.getByRole("button", { name: "確認へ進む" }).first().click();
  await expect(page.getByRole("heading", { name: "確認して確定" })).toBeVisible();
  await expect(page.getByText("入力もれが 3 つあります。入力もれがあるうちは確定できません（保存はできます）。")).toBeVisible();
  await expect(page.getByRole("button", { name: "確定する" })).toBeDisabled();
});
