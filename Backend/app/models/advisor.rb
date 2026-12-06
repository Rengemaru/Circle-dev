# 顧問。ログインしない。サークルごとに複数。
class Advisor < ApplicationRecord
  belongs_to :circle

  validates :name, presence: true
  # 書類に自動で入る値なので、どの様式の欄にも入る長さ・形に止める（InputLimits。TASK_22）
  validates :name, length: { maximum: InputLimits::PERSON_NAME }
  validates :title, length: { maximum: InputLimits::ADVISOR_TITLE }
  validates :phone, format: { with: InputLimits::PHONE_FORMAT, message: :phone_format }, allow_blank: true
  validates :position, numericality: { only_integer: true }
end
