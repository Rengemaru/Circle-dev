# 所属（誰がどのサークルの部員か）と、入部届・退部届の印。
# 同じ人が同じサークルに在籍中（withdrawn_at が空）の行は1つだけ。退部して入り直すと新しい行ができる。
class Membership < ApplicationRecord
  belongs_to :circle
  belongs_to :user
  has_many :officers

  # 入部届の印。not_yet：まだ、listed：届に載せた、submitted：提出ずみにした
  enum :entry_form, { not_yet: "not_yet", listed: "listed", submitted: "submitted" },
       prefix: true, validate: true
  # 退部届の印。not_applicable：対象外（在籍中）、ほかは入部届と同じ
  enum :withdrawal_form, { not_applicable: "not_applicable", not_yet: "not_yet", listed: "listed", submitted: "submitted" },
       prefix: true, validate: true

  scope :active, -> { where(withdrawn_at: nil) }

  validates :joined_at, presence: true
  validates :user_id, uniqueness: { scope: :circle_id, conditions: -> { where(withdrawn_at: nil) } },
                      if: :active?

  def active?
    withdrawn_at.nil?
  end
end
