import { defineConfig, devices } from "@playwright/test";

// 通しのテスト（Playwright）の設定。動かし方は README.md の「通しのテスト」。
// - 画面は Docker の e2e コンテナから http://localhost:3000 で開く（compose.yaml。画面のコンテナと同じ住所で動く）。
// - 流れどうしが同じ DB を使うので、1つずつ順に動かす（workers: 1、fullyParallel: false）。
//   始める前に DB をまっさらにする（Backend/db/seeds/e2e.rb）。
// - 失敗したら、スクリーンショット・動画・記録（trace）を test-results/ に、まとめを playwright-report/ に残す。
export default defineConfig({
  testDir: "./e2e",
  globalSetup: "./e2e/global-setup.ts",
  fullyParallel: false,
  workers: 1,
  forbidOnly: !!process.env.CI,
  retries: 0,
  // 開発用のサーバー（next dev）は、初めて開く画面をその場で作るので遅いことがある。そのぶん長めに待つ
  timeout: 120_000,
  expect: { timeout: 20_000 },
  reporter: [["list"], ["html", { open: "never" }]],
  use: {
    baseURL: process.env.E2E_BASE_URL ?? "http://localhost:3000",
    locale: "ja-JP",
    timezoneId: "Asia/Tokyo",
    screenshot: "only-on-failure",
    video: "retain-on-failure",
    trace: "retain-on-failure",
    navigationTimeout: 60_000,
  },
  projects: [{ name: "PC", use: { ...devices["Desktop Chrome"] } }],
});
