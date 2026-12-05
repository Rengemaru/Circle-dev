# 入部申請とその結果。却下も残し、同じ人から同じサークルへの行を数えて「何回目」を出す。
class JoinRequest < ApplicationRecord
  belongs_to :circle
  belongs_to :user
  belongs_to :decided_by, class_name: "User", optional: true

  # pending：申請中、accepted：受理、rejected：却下
  enum :status, { pending: "pending", accepted: "accepted", rejected: "rejected" }, validate: true
end
