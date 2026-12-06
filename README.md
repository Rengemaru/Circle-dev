# サークル書類管理システム

福山大学のサークルが学生課に出す書類を、様式どおりの PDF で作るシステムです。

設計と決定事項は、Notion の「サークル書類管理システム request 執行部」にまとめてあります。

## フォルダ

| フォルダ | 中身 |
| --- | --- |
| `Frontend/` | 画面（Next.js）。すべての画面を API（`/api/v1`）につないである。モックのデータはない |
| `Backend/` | API（Rails）。書類の PDF は `Backend/app/services/form_pdf/` が、`Backend/form_packages/` の様式から作る |
| `Docs/` | 大学の様式（原本と背景 PDF） |

## 手元で動かす

要るものは Docker だけです。Ruby や Node を PC に入れる必要はありません。

リポジトリの一番上で実行します。

```bash
docker compose up
```

最初の1回は、イメージの取得と導入で数分かかります。立ち上がったら次を開きます。

| 何 | 場所 |
| --- | --- |
| 画面 | http://localhost:3000 |
| API の生存確認 | http://localhost:3001/up |

画面を開くとログイン画面が出ます。開発では「開発用のログイン」に架空の利用者が並ぶので、選ぶとその人で入れます（中身は `Backend/db/seeds.rb`）。

画面から API へは、同じ住所の `/api/...` で届きます（Next.js が Rails へ中継します。設定は `Frontend/next.config.ts`）。

止めるときは `Ctrl + C` を押すか、別の画面で次を実行します。DB の中身は残ります。

```bash
docker compose down
```

## 番号がほかのアプリとぶつかるとき

3000 番や 3001 番をほかのアプリが使っていると、立ち上がりません。
`.env.example` を `.env` という名前で写し、番号を書き換えてください。

```bash
cp .env.example .env
```

`.env` は自分用の設定で、コミットされません。

画面の番号（`FRONTEND_PORT`）を変えると、API が書き込みを受け付ける送り元（`APP_ORIGINS`）も同じ番号になります（`compose.yaml`）。

## よく使うコマンド

`docker compose up` で立ち上げたまま、別の画面で実行します。

| やりたいこと | コマンド |
| --- | --- |
| バックエンドのテスト | `docker compose exec backend bin/rails test` |
| DB を作る・最新にする | `docker compose exec backend bin/rails db:prepare` |
| Rails のコンソール | `docker compose exec backend bin/rails console` |
| DB に直接つなぐ | `docker compose exec db psql -U circle -d circle_api_development` |
| フロントエンドの型チェック | `docker compose exec frontend npx tsc --noEmit` |
| フロントエンドの lint | `docker compose exec frontend npx eslint src` |
| ログを見る | `docker compose logs -f backend` |
| 定期の処理の一覧（消さない） | `docker compose exec backend bin/rails cleanup:graduates` / `cleanup:expired` |

## 自動の確認（CI）

PR を出したときと、`main` に入ったときに、GitHub が次の7つを自動で確かめます。設定は `.github/workflows/ci.yml` です。

PR を出す前に、手元で同じことを確かめられます。

| 確かめること | コマンド |
| --- | --- |
| バックエンド：書き方 | `docker compose exec backend bin/rubocop` |
| バックエンド：危ない書き方 | `docker compose exec backend bin/brakeman --no-pager` |
| バックエンド：gem の弱点 | `docker compose exec backend bin/bundler-audit` |
| バックエンド：テスト | `docker compose exec backend bin/rails test` |
| フロントエンド：型と書き方 | `docker compose exec frontend npx tsc --noEmit` と `npx eslint src` |
| フロントエンド：ビルド | `docker compose exec frontend npm run build` |
| 通しのテスト（Playwright） | `sh Frontend/e2e/run.sh`（下の「通しのテスト」） |

書き方の指摘は、多くが自動で直せます。

```bash
docker compose exec backend bin/rubocop -a
```

gem や npm パッケージに新しい版が出ると、月に1回、GitHub が更新の PR を自動で作ります（`.github/dependabot.yml`）。CI が通っていれば、マージして大丈夫です。

## 通しのテスト（Playwright）

人が画面で使う流れを、ブラウザ（Chromium）で自動に最後まで動かして確かめます。テストは `Frontend/e2e/` にあります。

| # | 流れ | ファイル |
| --- | --- | --- |
| 1 | 開発用ログイン → 初回登録 → 入部申請 → 部長が受理 | `01-join.spec.ts` |
| 2 | 部員が行事の申請を作る → 書く → 保存 → 確定 → PDF が開ける | `02-documents.spec.ts` |
| 3 | 部長が確定を取り消す → 版に戻す | `02-documents.spec.ts` |
| 4 | 部員は管理の画面が 403（権限がありません）、ほかのサークルは 404（見つかりません） | `04-permissions.spec.ts` |
| 5 | 全体の管理者がサークルを止める → 部員は読むだけになる | `05-suspend.spec.ts` |

リポジトリの一番上で、次の1行を実行します。

```bash
sh Frontend/e2e/run.sh
```

中でやっていること：

1. 通しのテスト専用の Docker プロジェクト `circle-e2e` で、DB・バックエンド・フロントエンドを立ち上げる（画面 http://localhost:3210、API http://localhost:3211）。ふだんの開発（`docker compose up`）の DB とは別なので、開発のデータは消えません。
2. その DB の中身をまっさらにして、架空のデータを入れ直す（`Backend/db/seeds/e2e.rb`。`db/seeds.rb` の架空の利用者に、流れ5で止めるための「架空サークルD」を足す）。
3. Playwright の公式イメージ（`compose.yaml` の `e2e`。Chromium 入り）でテストを動かす。PC にブラウザや Node を入れる必要はありません。

1つの流れだけ動かすときは、後ろにファイルを書きます。

```bash
sh Frontend/e2e/run.sh e2e/04-permissions.spec.ts
```

番号を変えたいときは `E2E_FRONTEND_PORT=3310 E2E_BACKEND_PORT=3311 sh Frontend/e2e/run.sh` のように書きます。

### 失敗したとき

失敗した流れのスクリーンショット・動画・記録（trace）が `Frontend/test-results/` に、まとめが `Frontend/playwright-report/` に残ります（どちらもコミットされません）。
CI で失敗したときは、Actions の実行の画面の「Artifacts」から `playwright-report` を落とせます。

まとめは `Frontend/playwright-report/index.html` をブラウザで開くと見られます。
記録（`test-results/` の中の `trace.zip`）は、https://trace.playwright.dev に落とすと、操作を1つずつ戻して画面を見られます（ファイルはブラウザの中だけで読まれ、どこにも送られません）。

### 知っておくこと

- `Backend/db/seeds/e2e.rb` は DB の中身を全部消します。開発かテストの環境で、`E2E_RESET=1` を付けたときだけ動きます（本番とデモでは止まる）。ふだんの開発の DB では動かさないでください。
- 開発用のログイン（開発とテストの環境だけにある口）を使います。Microsoft の本物のログインは通しません。
- 画面は開発用のサーバー（`next dev`）で動かします。最初の1回は画面を作るので時間がかかります。
- Playwright の版を上げるときは、`Frontend/package.json` の `@playwright/test` と、`compose.yaml` の `e2e` のイメージの版を必ず同じにします。
- 止めるときは `docker compose -p circle-e2e down`、全部消すときは `docker compose -p circle-e2e down --volumes` です。

## 定期の処理（保存期限と卒業）

毎日 4:00（日本時間）に、次の2つを続けて動かします。中身は `Backend/app/jobs/daily_cleanup_job.rb` と `Backend/app/services/cleanup/`、予定は `Backend/config/recurring.yml` です。

| 処理 | 消すもの |
| --- | --- |
| 卒業 | 卒業予定の年度が終わって1か月後（年度 2026 なら 2027年5月1日から）の人。学生番号のない人（全体の管理者の共用アドレス・教職員）と、卒業予定の年度が空の人は消さない |
| 保存期限 | 最後の版から年数（設定 `retention_years`、今は5年）がたった書類、書類の残らない行事、年数がたった操作の記録 |

- 動かすのは `compose.yaml` の `jobs`（Solid Queue の `bin/jobs`）です。`docker compose up` で一緒に立ち上がります。予定は別の DB（`circle_api_development_queue`）に置きます。
- **開発では「一覧だけ」で動き、何も消しません**（`CLEANUP_DRY_RUN=1`）。何を消すことになるかは `Backend/log/development.log` の `[cleanup]` の行に出ます。
- 手で一覧を見る・消す命令：

| やりたいこと | コマンド |
| --- | --- |
| 卒業で消える人の一覧 | `docker compose exec backend bin/rails cleanup:graduates` |
| 保存期限で消える書類などの一覧 | `docker compose exec backend bin/rails cleanup:expired` |
| ある日に動いたとしての一覧 | `docker compose exec backend bin/rails cleanup:graduates AS_OF=2029-05-01` |
| 本当に消す（元に戻せない） | 後ろに `EXECUTE=1` を付ける |

- 本当に消して試すときは、ふだんの DB ではなく、自分専用のプロジェクトで動かします。毎分動かす例：

```bash
CLEANUP_DRY_RUN=0 CLEANUP_SCHEDULE="* * * * * Asia/Tokyo" docker compose -p circle-try up -d
```

- 本当に消したときは、消す前に件数を、消した後に結果を、操作の記録に残します（`purge_graduates_start`・`purge_graduates_finish`・`purge_expired_start`・`purge_expired_finish`。「誰が」は「定期の処理」）。1人・書類1つごとにまとめて消すので、途中で失敗しても、その1件は元のまま残ります。

## gem やパッケージを足したとき

`Gemfile` や `package.json` を変えたあとは、立ち上げ直すと自動で入ります。

```bash
docker compose up
```

うまく入らないときは、イメージを作り直します。

```bash
docker compose build
```

## 中身を全部やり直したいとき

DB の中身、gem、パッケージを全部消して、最初からやり直します。**DB のデータも消えます。**

```bash
docker compose down --volumes
```

## 知っておくこと

- `compose.yaml` は開発用です。本番用の構成ではありません。
- 開発用の DB のパスワードは `.env.example` に書いてあります。手元でしか動かない DB なので、秘密ではありません。本番のパスワードは別に扱います。
- Docker を使わずに PC で直接動かすこともできます。その場合は、手元の PostgreSQL に今までどおりつながります。
- 書類の PDF の試し刷りは `docker compose exec backend bin/rails "form_packages:sample[event_application]"` で作れます（`Backend/tmp/form_pdf/` に出ます）。新しい版の配置データを作るときに座標を調べる方眼は `form_packages:grid` です。使い方は `Backend/lib/tasks/form_packages.rake` の先頭に書いてあります。
