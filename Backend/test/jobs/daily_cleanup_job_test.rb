require "test_helper"
require_relative "../support/method_swap"
require "fugit"

# 毎日の定期の処理（DailyCleanupJob）と、その予定（config/recurring.yml）。
class DailyCleanupJobTest < ActiveSupport::TestCase
  include MethodSwap
  def graduate!(user)
    user.update_columns(graduation_year: 2000)
  end

  test "卒業した人と、保存期限を過ぎた書類を消す" do
    graduate!(users(:president))
    document = documents(:alpha_draft_application)
    document.update_columns(created_at: 10.years.ago)
    DocumentVersion.where(document_id: document.id).update_all(created_at: 10.years.ago)

    DailyCleanupJob.perform_now(dry_run: false)

    assert_not User.exists?(users(:president).id)
    assert_not Document.exists?(document.id)
    assert AuditLog.exists?(action: "purge_graduates_finish")
    assert AuditLog.exists?(action: "purge_expired_finish")
  end

  test "一覧だけのときは何も消さない" do
    graduate!(users(:president))

    assert_no_difference [ -> { User.count }, -> { AuditLog.count } ] do
      DailyCleanupJob.perform_now(dry_run: true)
    end
  end

  test "dry_run を渡さなければ設定（CLEANUP_DRY_RUN）に従う。開発は既定で一覧だけ、テストと本番は本当に消す" do
    graduate!(users(:president))
    assert_not Cleanup.dry_run_default?, "テストの環境の既定は「本当に消す」"

    begin
      Rails.application.config.x.cleanup_dry_run = true
      DailyCleanupJob.perform_now
    ensure
      Rails.application.config.x.cleanup_dry_run = false
    end
    assert User.exists?(users(:president).id)

    DailyCleanupJob.perform_now
    assert_not User.exists?(users(:president).id)
  end

  test "1件でも消せなかったら、ほかを消し終えてから失敗を出す" do
    graduate!(users(:president))
    graduate!(users(:member))
    real_new = Cleanup::Anonymizer.method(:new)
    member_id = users(:member).id
    failing = lambda do |user|
      raise ActiveRecord::StatementInvalid, "架空の失敗" if user.id == member_id

      real_new.call(user)
    end

    error = swap_method(Cleanup::Anonymizer, :new, failing) do
      assert_raises(Cleanup::Failed) { DailyCleanupJob.perform_now(dry_run: false) }
    end

    assert_match "1 件", error.message
    assert User.exists?(member_id)
    assert_not User.exists?(users(:president).id)
  end

  test "予定は開発と本番の両方で、毎日 4:00（日本時間）に DailyCleanupJob を動かす" do
    config = ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/recurring.yml"))

    %w[development production].each do |env|
      task = config.fetch(env).fetch("daily_cleanup")
      assert_equal "DailyCleanupJob", task["class"]
      cron = Fugit.parse_cron(task["schedule"])
      assert_not_nil cron, "#{env} の schedule が cron として読めない"
      next_run = cron.next_time(Time.utc(2026, 12, 6, 12)).to_t
      assert_equal Time.utc(2026, 12, 6, 19), next_run.utc, "日本時間の 12/7 4:00（UTC の 12/6 19:00）"
    end
  end
end
