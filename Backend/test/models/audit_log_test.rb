require "test_helper"

class AuditLogTest < ActiveSupport::TestCase
  test "架空の記録は正しい" do
    assert audit_logs(:alpha_accept).valid?
  end

  test "何に対しての記録かを UUID で指せる" do
    log = audit_logs(:alpha_accept)
    assert_equal join_requests(:member_to_alpha).id, log.target_id
  end

  test "記録を足せる（全体の操作はサークルが空）" do
    log = AuditLog.new(actor: users(:president), actor_name: "架空 一郎", action: "change_settings",
                       operator_name: "架空 執行部員", detail: { "before" => 5, "after" => 6 })
    assert log.save
    assert log.created_at.present?
  end

  test "何をしたかは必須" do
    assert_not AuditLog.new(actor_name: "架空 一郎").valid?
  end

  test "記録は書き換えられない" do
    log = audit_logs(:alpha_accept)
    assert_raises(ActiveRecord::ReadOnlyRecord) { log.update!(action: "reject_join_request") }
    assert_equal "accept_join_request", log.reload.action
  end

  test "記録は消せない" do
    log = audit_logs(:alpha_accept)
    assert_raises(ActiveRecord::ReadOnlyRecord) { log.destroy }
    assert AuditLog.exists?(log.id)
  end

  test "created_at だけを持つ" do
    assert_includes AuditLog.column_names, "created_at"
    assert_not_includes AuditLog.column_names, "updated_at"
    assert_includes AuditLog.column_names, "operator_name"
  end

  test "操作した人のアカウントが消えても記録は残る" do
    log_id = audit_logs(:alpha_accept).id
    users(:president).destroy!
    log = AuditLog.find(log_id)
    assert_nil log.actor_id
    assert_equal "架空 一郎", log.actor_name
  end
end
