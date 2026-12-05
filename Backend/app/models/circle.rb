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

  validates :name, presence: true
end
