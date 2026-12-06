# 利用者（本人のプロフィール）。
#
# - 全体の管理者かどうかは DB に持たない。サーバーの設定（SUPER_ADMIN_EMAILS）で決める。
# - 学部・学科と学年は持たない。学部・学科は学生番号の最初の2桁から config/departments.yml で引く。
# - 学生番号は初めてログインしたときにメールアドレスから取り出して入れる。後から変えられない。
#   学生番号を取り出せない人（教職員など）は空。
# - 行はログインしたときに作る。氏名などは初回登録（POST /me）で入れるので、
#   その入力の決まりは valid?(:registration) / save(context: :registration) で確かめる。
class User < ApplicationRecord
  STUDENT_ID_FORMAT = /\A[0-9]{7}\z/

  has_many :memberships
  has_many :join_requests
  has_many :circle_blocks

  attr_readonly :student_id

  normalizes :student_id, with: ->(value) { value.presence }

  validates :entra_oid, presence: true, uniqueness: true
  validates :email, presence: true
  validates :student_id, format: { with: STUDENT_ID_FORMAT }, uniqueness: true, allow_nil: true
  validates :graduation_year, numericality: { only_integer: true }, allow_nil: true
  # 書類に自動で入る値なので、どの様式の欄にも入る長さ・形に止める（InputLimits。TASK_22）
  validates :name, length: { maximum: InputLimits::PERSON_NAME }, allow_nil: true
  validates :phone, format: { with: InputLimits::PHONE_FORMAT, message: :phone_format }, allow_blank: true

  # 学生番号のない人（教職員など）が書くのは氏名だけ。卒業の自動削除の対象にならないので、残すかは聞かない。
  with_options on: :registration do
    validates :name, presence: true
    validates :keep_after_graduation, inclusion: { in: [ true, false ] }, if: :student_id?
  end

  def registered?
    name.present? && (student_id.nil? || !keep_after_graduation.nil?)
  end

  # 全体の管理者かどうか。DB には持たず、設定（SUPER_ADMIN_EMAILS）と毎回比べる。
  def super_admin?
    AuthConfig.current.super_admin?(email)
  end

  def suspended?
    suspended_at.present?
  end
end
