# モックデータ

画面のモックが表示するデータです。すべて架空で、実在の人の情報は入っていません。

- 画面は JSON を直接読まず、`src/lib/mock.ts` の関数を通して読みます。
  API ができたら、この関数の中身を API の呼び出しに差し替えます。
- 表示を変えたいときは、この folder の JSON を書き換えます。
- `me.json` の `superAdmin` を false にすると「全体の管理」が消えます。
  `memberships` の `circleAdmin` を false にすると「サークルの管理」が消えます。
- 「今日」は `meta.json` の `today` で決まります（やることの判定に使います）。
