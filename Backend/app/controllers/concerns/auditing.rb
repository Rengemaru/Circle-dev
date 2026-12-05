# 操作の記録（audit_logs）を書く部品。
#
# 操作と同じトランザクションの中で呼ぶ。操作が失敗したら（403 や 422）記録も増えない。
# detail には電話番号を入れない（記録はサークルの管理者が見られるため）。
#
# action の名前（このファイルが一覧の正）：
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
module Auditing
  extend ActiveSupport::Concern

  private

  def record_audit(action, circle:, target: nil, detail: {})
    AuditLog.create!(
      actor: current_user,
      actor_name: current_user.name,
      circle: circle,
      action: action,
      target_type: target&.class&.name,
      target_id: target&.id,
      detail: detail
    )
  end
end
