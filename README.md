# サークル書類管理システム

福山大学のサークルが学生課に出す書類を、様式どおりの PDF で作るシステムです。

設計と決定事項は、Notion の「サークル書類管理システム request 執行部」にまとめてあります。

## フォルダ

| フォルダ | 中身 |
| --- | --- |
| `Frontend/` | 画面（Next.js）。ログイン・プロフィール・入部申請・サークルの管理は API につないである。ホームの中身・書類・全体の管理はまだモックで、データは `Frontend/src/mock` の JSON から読む |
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

3つを立ち上げたまま、別の画面で実行します。

| やりたいこと | コマンド |
| --- | --- |
| バックエンドのテスト | `docker compose exec backend bin/rails test` |
| DB を作る・最新にする | `docker compose exec backend bin/rails db:prepare` |
| Rails のコンソール | `docker compose exec backend bin/rails console` |
| DB に直接つなぐ | `docker compose exec db psql -U circle -d circle_api_development` |
| フロントエンドの型チェック | `docker compose exec frontend npx tsc --noEmit` |
| フロントエンドの lint | `docker compose exec frontend npx eslint src` |
| ログを見る | `docker compose logs -f backend` |

## 自動の確認（CI）

PR を出したときと、`main` に入ったときに、GitHub が次の6つを自動で確かめます。設定は `.github/workflows/ci.yml` です。

PR を出す前に、手元で同じことを確かめられます。

| 確かめること | コマンド |
| --- | --- |
| バックエンド：書き方 | `docker compose exec backend bin/rubocop` |
| バックエンド：危ない書き方 | `docker compose exec backend bin/brakeman --no-pager` |
| バックエンド：gem の弱点 | `docker compose exec backend bin/bundler-audit` |
| バックエンド：テスト | `docker compose exec backend bin/rails test` |
| フロントエンド：型と書き方 | `docker compose exec frontend npx tsc --noEmit` と `npx eslint src` |
| フロントエンド：ビルド | `docker compose exec frontend npm run build` |

書き方の指摘は、多くが自動で直せます。

```bash
docker compose exec backend bin/rubocop -a
```

gem や npm パッケージに新しい版が出ると、月に1回、GitHub が更新の PR を自動で作ります（`.github/dependabot.yml`）。CI が通っていれば、マージして大丈夫です。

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
