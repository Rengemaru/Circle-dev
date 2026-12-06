# 役員。kind が部長か副部長の人が、そのサークルの管理者になる（権限を別の列に持たない）。
#
# 「部長・副部長が0人になる変更を止める」ルールはここには書かない。
# 役員はまとめて入れ替える（PUT /circles/:id/officers）ので、1行ずつ確かめると途中で0人になる瞬間に止まってしまう。
# また、退部や卒業では0人になってよい（全体の管理者が指定し直す）。入れ替えの API で確かめる。
class Officer < ApplicationRecord
  ADMIN_KINDS = %w[president vice_president].freeze

  belongs_to :circle
  belongs_to :membership
  has_one :user, through: :membership

  # president：部長、vice_president：副部長、treasurer：会計、other：その他（title に役名）
  enum :kind, { president: "president", vice_president: "vice_president", treasurer: "treasurer", other: "other" },
       validate: true

  scope :admins, -> { where(kind: ADMIN_KINDS) }

  validates :position, numericality: { only_integer: true }
  # 役員届に自動で入る役名なので、欄に入る長さに止める（InputLimits。TASK_22）
  validates :title, length: { maximum: InputLimits::OFFICER_TITLE }
  validate :membership_must_be_active_in_same_circle

  def admin?
    ADMIN_KINDS.include?(kind)
  end

  private

  def membership_must_be_active_in_same_circle
    return if membership.nil?

    errors.add(:membership, :invalid) unless membership.circle_id == circle_id && membership.active?
  end
end
