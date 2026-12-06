# 毎日1回動く定期の処理。卒業した人を消してから、保存期限を過ぎたものを消す。
# いつ動くかは config/recurring.yml（Solid Queue の定期実行。毎日 4:00 日本時間。開発者の決定・TASK_24）。
#
# dry_run を渡さなければ、環境変数 CLEANUP_DRY_RUN の設定に従う（開発は既定で「一覧だけ」、本番は本当に消す）。
# 一覧だけのときは操作の記録を書かず、件数をログに出すだけ。
# 1件でも消せなかったら最後に Cleanup::Failed を出す（ほかの件は消し終えてから。Solid Queue の失敗の一覧に残る）。
class DailyCleanupJob < ApplicationJob
  queue_as :default

  def perform(dry_run: Cleanup.dry_run_default?)
    graduation = Cleanup::Graduation.new(dry_run: dry_run).call
    retention = Cleanup::Retention.new(dry_run: dry_run).call
    log(graduation, retention)

    failures = graduation.failures.size + retention.failures.size
    raise Cleanup::Failed, "定期の処理で #{failures} 件を消せませんでした（ログを見てください）" if failures.positive?
  end

  private

  def log(graduation, retention)
    mode = graduation.dry_run ? "一覧だけ（消していない）" : "消した"
    Rails.logger.info(
      "[cleanup] #{mode}：卒業 #{graduation.targets.size} 人（消した #{graduation.deleted.size}）、" \
      "保存期限 #{retention.retention_years} 年：書類 #{retention.documents.size}・行事 #{retention.events}・操作の記録 #{retention.audit_logs}" \
      "（消した #{retention.deleted.presence || '-'}）"
    )
  end
end
