# すべての環境（本番・開発・テスト）に要る初期データ。何回動かしても同じ結果になるように書く。
# 動かし方：docker compose exec backend bin/rails db:seed
#
# 個人情報を含む実データは書かない。

# 保存期限の年数（DB 設計 §3 settings。初期値 5）。すでにあれば変えない（全体の管理者が変えた値を守る）。
Setting.find_or_create_by!(key: "retention_years") do |setting|
  setting.value = "5"
end

# ---- ここから下は開発だけ ----
# 開発用のログイン口（POST /api/v1/auth/dev_login）で選ぶ、架空の利用者8人と架空のサークル2つ。
# 顔ぶれはテスト設計の権限の表と同じ。すべて架空（example.com は実在しないドメイン、学生番号は 99 から始まる架空の番号）。
# 全体の管理者は kanri@example.com（開発の設定 SUPER_ADMIN_EMAILS の既定値。config/initializers/auth.rb）。
if Rails.env.development?
  dev_user = lambda do |email, **attrs|
    User.find_or_create_by!(email: email) do |user|
      user.entra_oid = "dev-#{Digest::UUID.uuid_v5(Digest::UUID::URL_NAMESPACE, email)}"
      user.student_id = AuthConfig.current.student_id_from(email)
      user.assign_attributes(attrs)
    end
  end

  dev_user.call("kanri@example.com", name: "架空 執行部")
  president = dev_user.call("x9900101@example.com", name: "架空 部長", phone: "000-0000-0101",
                                                    graduation_year: 2028, keep_after_graduation: true)
  vice_president = dev_user.call("x9900102@example.com", name: "架空 副部長", phone: "000-0000-0102",
                                                         graduation_year: 2028, keep_after_graduation: true)
  member = dev_user.call("x9900103@example.com", name: "架空 部員", phone: "000-0000-0103",
                                                 graduation_year: 2029, keep_after_graduation: false)
  other_member = dev_user.call("x9900104@example.com", name: "架空 他部員", phone: "000-0000-0104",
                                                       graduation_year: 2027, keep_after_graduation: true)
  unaffiliated = dev_user.call("x9900105@example.com", name: "架空 無所属", graduation_year: 2030, keep_after_graduation: true)
  dev_user.call("x9900106@example.com", name: "架空 停止中", graduation_year: 2028, keep_after_graduation: true,
                                        suspended_at: Time.zone.local(2026, 12, 1))
  dev_user.call("shokuin@example.com", name: "架空 職員")

  circle_a = Circle.find_or_create_by!(name: "架空サークルA") { |circle| circle.room_number = "A-101" }
  circle_b = Circle.find_or_create_by!(name: "架空サークルB")
  # 全体の管理者のホーム（管理者がいないサークル）と、管理者の指定を試すためのサークル。部員も管理者もいない
  Circle.find_or_create_by!(name: "架空サークルC")

  join = lambda do |circle, user|
    Membership.active.find_or_create_by!(circle: circle, user: user) do |membership|
      membership.joined_at = Time.zone.local(2026, 4, 1)
      membership.entry_form = "submitted"
    end
  end

  { president => "president", vice_president => "vice_president" }.each_with_index do |(user, kind), index|
    membership = join.call(circle_a, user)
    Officer.find_or_create_by!(circle: circle_a, membership: membership, kind: kind) { |officer| officer.position = index + 1 }
  end
  join.call(circle_a, member)
  join.call(circle_b, other_member)

  # サークルの管理の画面を試すためのデータ：顧問1人と、無所属の人からの入部申請1件（申請中）
  Advisor.find_or_create_by!(circle: circle_a, name: "架空 顧問") do |advisor|
    advisor.title = "教授"
    advisor.phone = "000-0000-0100"
    advisor.position = 1
  end
  JoinRequest.find_or_create_by!(circle: circle_a, user: unaffiliated)

  puts "開発用の架空の利用者を入れました（利用者 #{User.count} 人、サークル #{Circle.count} つ）"
end
