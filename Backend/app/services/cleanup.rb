# 毎日動く定期の処理（DailyCleanupJob）の部品。
#
#   Cleanup::Graduation … 卒業した人を消す（卒業予定の年度が終わって1か月後）
#   Cleanup::Retention  … 保存期限を過ぎた書類・行事・操作の記録を消す
#   Cleanup::Anonymizer … 「残さない」人の氏名と学生番号を「匿名」にする（Graduation から呼ぶ）
#
# どちらも dry_run: true なら、消す対象を一覧にするだけで何も変えない（操作の記録も書かない）。
# 本当に消すときは、消す前に件数を操作の記録に書き（*_start）、終わったら結果を書く（*_finish）。
# 1人・書類1つごとに1つのトランザクションで消すので、途中で失敗しても、その1件は元のまま残る。
#
# 決まりの正は Notion の要件メモ §3・§5-2、DB 設計 §4、TASK_24。
module Cleanup
  # 操作の記録の「誰が」に書く名前（アカウントはないので actor_id は空）
  ACTOR_NAME = "定期の処理".freeze
  # 卒業の日と保存期限は日本の暦で数える（Rails の time_zone は UTC のまま）
  ZONE = ActiveSupport::TimeZone["Asia/Tokyo"]

  # 1件を消すのに失敗したときの控え。ジョブは最後にまとめて Failed を出す（Solid Queue の失敗に残す）
  Failure = Data.define(:id, :error)

  class Failed < StandardError; end

  module_function

  # 本当に消さず一覧だけにするか（環境変数 CLEANUP_DRY_RUN。config/application.rb）
  def dry_run_default?
    Rails.application.config.x.cleanup_dry_run
  end

  # at は処理の基準の時刻（本当に消すときは今。テストで先の日付にしたときも、この記録が同じ回の保存期限で消えないように）
  def record!(action, detail, at:)
    AuditLog.create!(actor: nil, actor_name: ACTOR_NAME, circle: nil, action: action, detail: detail, created_at: at)
  end
end
