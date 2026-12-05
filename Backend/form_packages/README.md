# 書類のまとまり（form_packages）

書類の種類1つ ＝ まとまり1つ。まとまりの中に、版（v1、v2 …）を積み重ねて持ちます。
くわしい決まりは Notion の「書類のまとまりの設計」にあります。

```
form_packages/
├ fingerprints.yml        版ごとの中身の指紋（手で書き換えない）
└ <種類>/                 半角の英小文字・数字・アンダーバー（documents.kind と同じ名前）
   └ v1/
      ├ package.yml       定義ファイル（何を入力するか、誰が作れるか、どの様式を出すか）
      ├ sample.json       試し刷り用の架空データ（実在の人の情報は入れない）
      └ templates/        様式（<名前>.pdf が背景 PDF、<名前>.json が配置データ）
```

## 決まり

- すでにある版は、1文字も書き換えない。消さない。直したいときは、新しい版（v2 など）のフォルダを足す。
- 今使うのは、種類ごとに一番新しい版。過去の書類は、作ったときの版で PDF を出す。
- 定義ファイルに書ける部品・出どころ・動き・計算は `lib/form_packages/catalog.rb` の一覧にあるものだけ。

## 新しい版を足す手順

1. 一番新しい版のフォルダを丸ごと写して、番号を1つ上げる（例：`v1` → `v2`）。
2. `package.yml` の `version` と `note` を書き換え、様式や項目を直す。
3. 検査を通す：`docker compose exec backend bin/rails form_packages:check`
4. 指紋を控える：`docker compose exec backend bin/rails form_packages:fingerprint`
5. もう一度検査して、エラーが0件なら終わり。テスト（`bin/rails test`）にも同じ検査が入っている。
