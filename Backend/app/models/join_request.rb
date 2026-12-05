# 入部申請とその結果。却下も残し、同じ人から同じサークルへの行を数えて「何回目」を出す。
class JoinRequest < ApplicationRecord
  belongs_to :circle
  belongs_to :user
  belongs_to :decided_by, class_name: "User", optional: true

  # pending：申請中、accepted：受理、rejected：却下
  enum :status, { pending: "pending", accepted: "accepted", rejected: "rejected" }, validate: true

  # ブロック中の人の申請中の申請。本人には「申請中」と見せ、管理者の一覧と件数には出さない
  # （Notion「API 設計」自分と入口。ブロックされたことを本人に見せないため）。
  scope :hidden_by_block, lambda {
    pending.where(
      "EXISTS (SELECT 1 FROM circle_blocks WHERE circle_blocks.circle_id = join_requests.circle_id " \
      "AND circle_blocks.user_id = join_requests.user_id)"
    )
  }
  scope :visible_to_admins, -> { where.not(id: hidden_by_block) }
end
