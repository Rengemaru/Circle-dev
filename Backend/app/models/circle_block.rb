# サークルごとのブロック。
class CircleBlock < ApplicationRecord
  belongs_to :circle
  belongs_to :user
  belongs_to :blocked_by, class_name: "User", optional: true

  validates :user_id, uniqueness: { scope: :circle_id }
end
