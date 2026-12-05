# サークル。
class Circle < ApplicationRecord
  has_many :advisors, -> { order(:position) }
  has_many :join_requests
  has_many :circle_blocks
  has_many :memberships
  has_many :officers, -> { order(:position) }
  has_many :events
  has_many :documents
  has_many :audit_logs

  # active：活動中、inactive：止まっている
  enum :status, { active: "active", inactive: "inactive" }, validate: true

  # 同じ名前のサークルは作らない（入部申請の一覧で見分けられなくなるため）
  validates :name, presence: true, uniqueness: true
  # 略称（部室借用誓約書の本文に使う。空なら団体名）。Notion「書類のまとまりの設計」§6-3
  validates :short_name, length: { maximum: 10 }
end
