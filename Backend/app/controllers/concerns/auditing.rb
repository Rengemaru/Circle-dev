# 操作の記録（audit_logs）を書く部品。
#
# 操作と同じトランザクションの中で呼ぶ。操作が失敗したら（403 や 422）記録も増えない。
# detail には電話番号を入れない（記録はサークルの管理者が見られるため）。
#
# action の名前と意味（使ってよい名前の一覧の正は AuditLog::ACTIONS。名前を足したらそちらにも足す）：
#   accept_join_request  入部申請を受理した        reject_join_request  却下した
#   delete_join_request  入部申請の履歴を消した
#   block_user           ブロックした              unblock_user         ブロックを外した
#   withdraw_member      退部にした                mark_submitted       届をまとめて「提出ずみ」にした
#   change_officers      役員を入れ替えた          update_circle        サークルの設定を直した
#   add_advisor          顧問を足した              update_advisor       顧問を直した
#   remove_advisor       顧問を外した
#   confirm_document     書類を確定した            unconfirm_document   確定を取り消した
#   delete_document      書類を消した              revert_document      過去の版に戻した
#   duplicate_document   書類を複製した
#
# 全体の管理（/admin/...）：
#   create_circle        サークルを作った          update_settings      設定（保存期限の年数）を変えた
#   suspend_circle       サークルを止めた ※        resume_circle        サークルを再開した ※
#   assign_officers      管理者を指定した ※
#   suspend_user         利用者を停止した ※        resume_user          利用者を再開した ※
#   view_phone           電話番号を見た ※
#
# 定期の処理（app/services/cleanup.rb。操作した人は「定期の処理」）：
#   purge_graduates_start / purge_graduates_finish  卒業した人を消し始めた / 消し終えた
#   purge_expired_start / purge_expired_finish      保存期限を過ぎたものを消し始めた / 消し終えた
#
# ※ は強い操作。全体の管理者は執行部の共用アドレスなので、操作した人の名前（operator_name）を必ず残す
#   （要件メモ §2「全体の管理者の決め方」。空なら 422。Admin::BaseController#require_operator_name!）。
module Auditing
  extend ActiveSupport::Concern

  private

  def record_audit(action, circle:, target: nil, detail: {}, operator_name: nil)
    AuditLog.create!(
      actor: current_user,
      actor_name: current_user.name,
      circle: circle,
      action: action,
      target_type: target&.class&.name,
      target_id: target&.id,
      detail: detail,
      operator_name: operator_name.presence
    )
  end
end
