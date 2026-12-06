# 通しのテスト（Playwright。Frontend/e2e）を始める前に、DB の中身をまっさらにして入れ直す。
# DB の形（テーブルや列）は変えない。中身だけを消して、db/seeds.rb の架空のデータと、下の通しのテスト用のデータを入れる。
#
# 動かし方（README.md の「通しのテスト」。通しのテスト専用の Docker プロジェクトの中で動かす）：
#   docker compose -p circle-e2e exec -e E2E_RESET=1 backend bin/rails runner db/seeds/e2e.rb
#
# 中身を全部消すので、次の2つがそろわないと動かない。
# - 開発かテストの環境（本番とデモでは止まる）
# - 環境変数 E2E_RESET=1（ふだんの開発用 DB でうっかり動かさないため）
#
# 個人情報を含む実データは書かない。すべて架空（example.com は実在しないドメイン、学生番号は 99 から始まる架空の番号）。

unless Rails.env.development? || Rails.env.test?
  abort "db/seeds/e2e.rb は開発とテストの環境だけで動かせます（今は #{Rails.env}）"
end
abort "db/seeds/e2e.rb は DB の中身を全部消します。動かすときは E2E_RESET=1 を付けてください" unless ENV["E2E_RESET"] == "1"

connection = ActiveRecord::Base.connection
keep = [ ActiveRecord::Base.schema_migrations_table_name, ActiveRecord::Base.internal_metadata_table_name ]
connection.truncate_tables(*(connection.tables - keep))

# 開発用の架空の利用者8人とサークル3つ（db/seeds.rb。開発の環境だけで入る）
Rails.application.load_seed

# ---- ここから下は通しのテストだけで使うデータ ----
# 流れ5（全体の管理者がサークルを止める）は、ほかの流れとぶつからないように、専用のサークルと部員を使う。
stopper = User.find_or_create_by!(email: "x9900107@example.com") do |user|
  user.entra_oid = "dev-#{Digest::UUID.uuid_v5(Digest::UUID::URL_NAMESPACE, user.email)}"
  user.student_id = AuthConfig.current.student_id_from(user.email)
  user.assign_attributes(name: "架空 停止確認部員", phone: "000-0000-0107", graduation_year: 2029, keep_after_graduation: true)
end
circle_d = Circle.find_or_create_by!(name: "架空サークルD")
Membership.active.find_or_create_by!(circle: circle_d, user: stopper) do |membership|
  membership.joined_at = Time.zone.local(2026, 4, 1)
  membership.entry_form = "submitted"
end

puts "通しのテスト用に DB を入れ直しました（利用者 #{User.count} 人、サークル #{Circle.count} つ）"
