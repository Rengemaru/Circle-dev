# 操作の記録。追記だけで、書き換えと削除はできない。created_at だけを持つ。
#
# action は enum にしていない。記録する操作は機能を足すたびに増えるため、
# 記録を書く側（API）で決まった名前を使う（例：accept_join_request、change_officers、view_phone）。
class AuditLog < ApplicationRecord
  include AppendOnly

  belongs_to :actor, class_name: "User", optional: true
  belongs_to :circle, optional: true # 全体の操作は空

  validates :action, presence: true
end
