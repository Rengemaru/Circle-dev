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
end
