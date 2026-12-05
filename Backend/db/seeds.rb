# すべての環境（本番・開発・テスト）に要る初期データ。何回動かしても同じ結果になるように書く。
# 動かし方：docker compose exec backend bin/rails db:seed
#
# 個人情報を含む実データは書かない。

# 保存期限の年数（DB 設計 §3 settings。初期値 5）。すでにあれば変えない（全体の管理者が変えた値を守る）。
Setting.find_or_create_by!(key: "retention_years") do |setting|
  setting.value = "5"
end
