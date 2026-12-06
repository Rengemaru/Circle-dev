require "test_helper"

# 全体の管理：操作の記録・設定・ホーム（/api/v1/admin/audit_logs、settings、home）と、誰でも読める設定（/api/v1/settings）。
class AdminMiscTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:super_admin) }

  test "全体の記録は、どのサークルの記録も、サークルに関係しない記録も出る。サークルの名前が付く" do
    global = AuditLog.create!(actor: users(:super_admin), actor_name: "架空 執行部", action: "suspend_user", operator_name: "架空 操作者")
    api :get, "/api/v1/admin/audit_logs"
    assert_response :ok
    rows = json["audit_logs"]
    assert_equal global.id, rows.first["id"], "新しい順"
    assert_equal [ nil, "架空 操作者" ], rows.first.values_at("circle_name", "operator_name")
    alpha = rows.find { |row| row["id"] == audit_logs(:alpha_accept).id }
    assert_equal circles(:alpha).name, alpha["circle_name"]
  end

  test "全体の記録は circle_id（none でサークルに関係しないもの）・種類・期間で絞れる" do
    AuditLog.create!(actor: users(:super_admin), actor_name: "架空 執行部", action: "view_phone")
    api :get, "/api/v1/admin/audit_logs", circle_id: "none"
    assert_equal [ "view_phone" ], json["audit_logs"].map { |row| row["action"] }
    api :get, "/api/v1/admin/audit_logs", circle_id: circles(:alpha).id
    assert_equal [ audit_logs(:alpha_accept).id ], json["audit_logs"].map { |row| row["id"] }
    api :get, "/api/v1/admin/audit_logs", action_type: "view_phone"
    assert_equal 1, json["total"]
    api :get, "/api/v1/admin/audit_logs", from: "2000-01-01", to: "2000-01-02"
    assert_equal 0, json["total"]
    api :get, "/api/v1/admin/audit_logs", from: "きのう"
    assert_response :unprocessable_entity
  end

  test "「誰が」の一覧は、記録に出てくる人を1人1行で、名前の順に返す。名前は一番新しい記録のもの" do
    AuditLog.create!(actor: users(:super_admin), actor_name: "架空 執行部（古い名前）", action: "view_phone", created_at: 2.days.ago)
    AuditLog.create!(actor: users(:super_admin), actor_name: "架空 執行部", action: "suspend_user")
    AuditLog.create!(actor: nil, actor_name: nil, action: "update_settings")
    api :get, "/api/v1/admin/audit_logs/actors"
    assert_response :ok
    actors = json["actors"]
    assert_equal actors.map { |row| row["id"] }.uniq, actors.map { |row| row["id"] }, "1人1行"
    assert_not_includes actors.map { |row| row["id"] }, nil, "誰でもない記録は出さない"
    admin = actors.find { |row| row["id"] == users(:super_admin).id }
    assert_equal [ "架空 執行部", AuditLog.where(actor: users(:super_admin)).count ], admin.values_at("name", "count")
    assert_equal actors.map { |row| row["name"].to_s }.sort, actors.map { |row| row["name"].to_s }

    # 一覧の id で、記録を「誰が」で絞れる
    api :get, "/api/v1/admin/audit_logs", actor_id: users(:super_admin).id
    assert_equal admin["count"], json["total"]
  end

  test "設定を見る・保存期限の年数を変える。変えたら記録に残る" do
    api :get, "/api/v1/admin/settings"
    assert_equal({ "retention_years" => 5 }, json["settings"])

    assert_difference -> { AuditLog.where(action: "update_settings").count } => 1 do
      api :patch, "/api/v1/admin/settings", retention_years: 7
    end
    assert_response :ok
    assert_equal 7, json.dig("settings", "retention_years")
    assert_equal 7, Setting.retention_years
    log = AuditLog.find_by!(action: "update_settings")
    assert_equal({ "before" => 5, "after" => 7 }, log.detail["retention_years"])

    assert_no_difference -> { AuditLog.count } do
      api :patch, "/api/v1/admin/settings", retention_years: "7" # 同じ値なら記録を増やさない
    end
    assert_response :ok
  end

  test "保存期限の年数は 1〜100 の整数だけ" do
    [ 0, 101, "5.5", "abc", nil, true ].each do |value|
      api :patch, "/api/v1/admin/settings", retention_years: value
      assert_equal [ 422, [ "invalid" ] ], [ response.status, error_detail_codes ], value.inspect
    end
    assert_equal 5, Setting.retention_years
  end

  test "設定の行がない DB でも、初期値の5年が読める（変えると行ができる）" do
    Setting.delete_all
    api :get, "/api/v1/admin/settings"
    assert_equal 5, json.dig("settings", "retention_years")
    api :patch, "/api/v1/admin/settings", retention_years: 3
    assert_equal 3, Setting.retention_years
  end

  test "誰でも読める設定：部員でも保存期限の年数が読める" do
    Setting.find_by!(key: "retention_years").update!(value: "6")
    sign_in_as users(:member)
    api :get, "/api/v1/settings"
    assert_response :ok
    assert_equal({ "retention_years" => 6 }, json["settings"])
  end

  test "全体の管理者のホーム：管理者がいないサークルを、止まっているものも含めて出す" do
    api :get, "/api/v1/admin/home"
    assert_response :ok
    todo = json["todos"].sole
    assert_equal "circles_without_admin", todo["type"]
    expected = [ circles(:beta), circles(:dormant), circles(:gamma) ].sort_by(&:name).map(&:id)
    assert_equal expected, todo["circles"].map { |row| row["id"] }
    assert_equal [ 3, "inactive" ], [ todo["count"], todo["circles"].find { |row| row["id"] == circles(:dormant).id }["status"] ]
  end

  test "全体の管理者のホーム：管理者がいないサークルがなければ、やることは空" do
    [ circles(:beta), circles(:gamma), circles(:dormant) ].each do |circle|
      membership = Membership.create!(circle: circle, user: users(:unaffiliated), joined_at: Time.current)
      Officer.create!(circle: circle, membership: membership, kind: :vice_president, position: 3)
    end
    api :get, "/api/v1/admin/home"
    assert_equal [], json["todos"]
  end
end
