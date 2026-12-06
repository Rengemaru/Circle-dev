require "test_helper"

# 操作の記録（Notion「テスト設計」3-7）。
class AuditLogsTest < ActionDispatch::IntegrationTest
  def alpha = circles(:alpha)

  # [ 記録の名前, 方法, 住所, 送る中身 ]。1つの操作で、記録がちょうど1行増える。
  def operations
    [
      [ "accept_join_request", :post, "/api/v1/join_requests/#{join_requests(:other_to_alpha).id}/accept", nil ],
      [ "reject_join_request", :post, "/api/v1/join_requests/#{join_requests(:other_to_alpha).id}/reject", nil ],
      [ "delete_join_request", :delete, "/api/v1/join_requests/#{join_requests(:member_to_alpha).id}", nil ],
      [ "block_user", :post, "/api/v1/circles/#{alpha.id}/blocks", { user_id: users(:unaffiliated).id } ],
      [ "unblock_user", :delete, "/api/v1/blocks/#{circle_blocks(:staff_blocked_by_alpha).id}", nil ],
      [ "withdraw_member", :post, "/api/v1/memberships/#{memberships(:member_alpha).id}/withdraw", nil ],
      [ "mark_submitted", :post, "/api/v1/circles/#{alpha.id}/memberships/mark_submitted",
        { form: "entry", membership_ids: [ memberships(:member_alpha).id ] } ],
      [ "change_officers", :put, "/api/v1/circles/#{alpha.id}/officers",
        { officers: [ { membership_id: memberships(:president_alpha).id, kind: "president" } ] } ],
      [ "update_circle", :patch, "/api/v1/circles/#{alpha.id}", { room_number: "B-303" } ],
      [ "add_advisor", :post, "/api/v1/circles/#{alpha.id}/advisors", { name: "架空 副顧問", phone: "000-0000-0200" } ],
      [ "update_advisor", :patch, "/api/v1/advisors/#{advisors(:alpha_advisor).id}", { phone: "000-0000-0300" } ],
      [ "remove_advisor", :delete, "/api/v1/advisors/#{advisors(:alpha_advisor).id}", nil ]
    ]
  end

  %w[accept_join_request reject_join_request delete_join_request block_user unblock_user withdraw_member mark_submitted
     change_officers update_circle add_advisor update_advisor remove_advisor].each do |name|
    test "#{name}：操作すると記録が1行増え、誰が・どのサークルで・何をしたかが残る" do
      _name, method, path, params = operations.find { |operation| operation.first == name }
      sign_in_as users(:president)
      assert_difference("AuditLog.count", 1) { api method, path, params }
      assert_includes [ 200, 201, 204 ], response.status, response.body

      log = AuditLog.order(:created_at).last
      assert_equal name, log.action
      assert_equal users(:president), log.actor
      assert_equal "架空 一郎", log.actor_name
      assert_equal alpha, log.circle
      assert_no_match(/000-0000/, log.detail.to_json, "記録に電話番号を書かない")
    end

    test "#{name}：権限がなくて失敗した操作では、記録が増えない" do
      _name, method, path, params = operations.find { |operation| operation.first == name }
      sign_in_as users(:member)
      assert_no_difference("AuditLog.count") { api method, path, params }
      assert_response :forbidden
    end
  end

  test "入力が正しくなくて失敗した操作（422・409）でも、記録が増えない" do
    sign_in_as users(:president)
    assert_no_difference("AuditLog.count") do
      api :put, "/api/v1/circles/#{alpha.id}/officers", officers: []
      assert_response :unprocessable_entity
      api :post, "/api/v1/circles/#{alpha.id}/advisors", title: "講師"
      assert_response :unprocessable_entity
      api :post, "/api/v1/circles/#{alpha.id}/blocks", user_id: users(:staff).id
      assert_response :conflict
      api :post, "/api/v1/memberships/#{memberships(:member_alpha_withdrawn).id}/withdraw"
      assert_response :conflict
    end
  end

  test "中身が変わらない直しでは、記録が増えない" do
    sign_in_as users(:president)
    assert_no_difference("AuditLog.count") do
      api :patch, "/api/v1/circles/#{alpha.id}", room_number: "A-101"
      assert_response :ok
    end
  end

  test "役員の変更の記録には、変更の前と後が残る" do
    sign_in_as users(:president)
    api :put, "/api/v1/circles/#{alpha.id}/officers",
        officers: [ { membership_id: memberships(:member_alpha).id, kind: "president" } ]
    detail = AuditLog.order(:created_at).last.detail
    assert_equal %w[president vice_president other], detail["before"].map { |row| row["kind"] }
    assert_equal [ { "kind" => "president", "membership_id" => memberships(:member_alpha).id,
                     "user_id" => users(:member).id, "user_name" => "架空 三子" } ], detail["after"]
  end

  test "全体の管理者がサークルの管理者の操作をしたときも、記録が残る" do
    sign_in_as users(:super_admin)
    assert_difference("AuditLog.count", 1) { api :patch, "/api/v1/circles/#{alpha.id}", room_number: "C-1" }
    assert_equal "架空 執行部", AuditLog.order(:created_at).last.actor_name
  end

  # ---- 記録を見る ----

  test "管理者は自分のサークルの記録を、新しい順に見られる。ほかのサークルの記録は混ざらない" do
    AuditLog.create!(actor: users(:other_circle_member), actor_name: "架空 四郎", circle: circles(:beta), action: "update_circle")
    sign_in_as users(:president)
    api :patch, "/api/v1/circles/#{alpha.id}", room_number: "B-303"

    get "/api/v1/circles/#{alpha.id}/audit_logs"
    assert_response :ok
    assert_equal 2, json["total"]
    assert_equal %w[update_circle accept_join_request], json["audit_logs"].map { |log| log["action"] }
    newest = json["audit_logs"].first
    assert_equal "架空 一郎", newest["actor_name"]
    assert_equal "Circle", newest["target_type"]
    assert_equal({ "before" => "A-101", "after" => "B-303" }, newest.dig("detail", "changes", "room_number"))
    assert_nothing_raised { Time.iso8601(newest["created_at"]) }
  end

  test "種類と、誰が、で絞れる" do
    sign_in_as users(:vice_president)
    api :patch, "/api/v1/circles/#{alpha.id}", room_number: "B-303"

    get "/api/v1/circles/#{alpha.id}/audit_logs", params: { action_type: "update_circle" }
    assert_equal [ "update_circle" ], json["audit_logs"].map { |log| log["action"] }

    get "/api/v1/circles/#{alpha.id}/audit_logs", params: { actor_id: users(:president).id }
    assert_equal [ "accept_join_request" ], json["audit_logs"].map { |log| log["action"] }

    get "/api/v1/circles/#{alpha.id}/audit_logs", params: { actor_id: "not-a-uuid" }
    assert_equal [], json["audit_logs"]
  end

  test "期間で絞れる。日付だけのときは日本時間のその日。形が違うと 422" do
    zone = ActiveSupport::TimeZone["Asia/Tokyo"]
    old = AuditLog.create!(actor_name: "架空", circle: alpha, action: "update_circle", created_at: zone.local(2026, 1, 10, 23, 30))
    sign_in_as users(:president)

    get "/api/v1/circles/#{alpha.id}/audit_logs", params: { from: "2026-01-10", to: "2026-01-10" }
    assert_equal [ old.id ], json["audit_logs"].map { |log| log["id"] }

    get "/api/v1/circles/#{alpha.id}/audit_logs", params: { to: "2026-01-09" }
    assert_equal [], json["audit_logs"]

    get "/api/v1/circles/#{alpha.id}/audit_logs", params: { from: "2026-01-10T23:00:00+09:00", to: "2026-01-10T23:45:00+09:00" }
    assert_equal [ old.id ], json["audit_logs"].map { |log| log["id"] }

    get "/api/v1/circles/#{alpha.id}/audit_logs", params: { from: "きのう" }
    assert_response :unprocessable_entity
    assert_equal "from", json.dig("error", "details").first["field"]
  end

  test "記録を書き換える・消す経路がない" do
    writes = Rails.application.routes.routes.select do |route|
      route.path.spec.to_s.include?("audit_logs") && route.verb != "GET"
    end
    assert_equal [], writes.map { |route| "#{route.verb} #{route.path.spec}" }
  end
end
