# 操作の記録。追記だけで、書き換えと削除はできない。created_at だけを持つ。
#
# action は DB の enum にしていない（記録する操作は機能を足すたびに増えるため）。
# そのかわり、使ってよい名前を ACTIONS に並べ、ここにない名前は保存できないようにする。
# 名前を足したら、画面の言葉（Frontend/src/lib/auditText.ts）にも足す（test/models/audit_log_test.rb が確かめる）。
class AuditLog < ApplicationRecord
  include AppendOnly

  # 記録の種類の一覧の正。意味は app/controllers/concerns/auditing.rb と app/services/cleanup.rb に書く。
  CIRCLE_ACTIONS = %w[
    accept_join_request reject_join_request delete_join_request
    block_user unblock_user withdraw_member mark_submitted
    change_officers update_circle add_advisor update_advisor remove_advisor
    confirm_document unconfirm_document delete_document revert_document duplicate_document
  ].freeze
  ADMIN_ACTIONS = %w[
    create_circle update_settings suspend_circle resume_circle assign_officers
    suspend_user resume_user view_phone
  ].freeze
  SYSTEM_ACTIONS = %w[
    purge_graduates_start purge_graduates_finish purge_expired_start purge_expired_finish
  ].freeze
  ACTIONS = (CIRCLE_ACTIONS + ADMIN_ACTIONS + SYSTEM_ACTIONS).freeze

  belongs_to :actor, class_name: "User", optional: true
  belongs_to :circle, optional: true # 全体の操作は空

  validates :action, presence: true, inclusion: { in: ACTIONS, allow_blank: true }
end
