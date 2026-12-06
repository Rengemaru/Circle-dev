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
    log = AuditLog.new(actor: users(:president), actor_name: "架空 一郎", action: "update_settings",
                       operator_name: "架空 執行部員", detail: { "before" => 5, "after" => 6 })
    assert log.save
    assert log.created_at.present?
  end

  test "一覧（ACTIONS）にない名前は保存できない" do
    log = AuditLog.new(actor_name: "架空 一郎", action: "unknown_action")
    assert_not log.valid?
    assert log.errors.added?(:action, :inclusion, value: "unknown_action")
  end

  test "API と定期の処理が書く名前は、すべて一覧（ACTIONS）にある" do
    written = Rails.root.glob("app/**/*.rb").flat_map do |path|
      path.read.scan(/(?:record_audit|Cleanup\.record!)\(\s*"([a-z_]+)"/).flatten +
        path.read.scan(/record_audit\(.*? \? "([a-z_]+)" : "([a-z_]+)"/).flatten
    end.uniq
    # 一覧にあって使われていない名前もない（拾えないときは、書き方が変わったのでこのテストを直す）
    assert_equal AuditLog::ACTIONS.sort, written.sort
  end

  # 画面に英語の名前が出ないように。Frontend がない所（Docker の backend コンテナ）では確かめない（CI では確かめる）
  test "一覧（ACTIONS）のすべてに、画面の日本語の名前がある" do
    labels = Rails.root.join("../Frontend/src/lib/auditText.ts")
    skip "Frontend/src/lib/auditText.ts が見えない" unless labels.exist?

    named = labels.read.scan(/^\s+([a-z_]+): "[^"]*[^\x00-\x7F][^"]*",$/).flatten
    assert_empty AuditLog::ACTIONS - named, "auditText.ts に日本語の名前がない種類がある"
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
