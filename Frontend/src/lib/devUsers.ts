// 開発用のログイン口（POST /api/v1/auth/dev_login）で選ぶ、架空の利用者。
// Backend/db/seeds.rb の顔ぶれと同じ（すべて架空。example.com は実在しないドメイン）。
// 開発のときだけログイン画面に出す。本番とデモには、Rails の側に口そのものがない。
export const devUsers = [
  { email: "kanri@example.com", label: "全体の管理者（架空 執行部）" },
  { email: "x9900101@example.com", label: "部長（架空 部長・架空サークルA）" },
  { email: "x9900102@example.com", label: "副部長（架空 副部長・架空サークルA）" },
  { email: "x9900103@example.com", label: "一般の部員（架空 部員・架空サークルA）" },
  { email: "x9900104@example.com", label: "ほかのサークルの部員（架空 他部員・架空サークルB）" },
  { email: "x9900105@example.com", label: "無所属（架空 無所属）" },
  { email: "x9900106@example.com", label: "停止中（架空 停止中）" },
  { email: "shokuin@example.com", label: "学生番号なし（架空 職員）" },
];
