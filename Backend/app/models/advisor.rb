# 顧問。ログインしない。サークルごとに複数。
class Advisor < ApplicationRecord
  belongs_to :circle

  validates :name, presence: true
  validates :position, numericality: { only_integer: true }
end
