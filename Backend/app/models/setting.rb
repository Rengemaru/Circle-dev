# 設定値。今は retention_years（保存期限の年数。初期値 5。db/seeds.rb で入れる）だけ。
class Setting < ApplicationRecord
  RETENTION_YEARS = "retention_years".freeze
  # seeds を流していない DB でも読めるように、行がなければ初期値を返す（要件メモ §5-2「一旦5年」）
  DEFAULT_RETENTION_YEARS = 5
  RETENTION_YEARS_RANGE = (1..100)

  validates :key, presence: true, uniqueness: true
  validates :value, presence: true

  def self.retention_years
    value = find_by(key: RETENTION_YEARS)&.value
    value.nil? ? DEFAULT_RETENTION_YEARS : Integer(value)
  end
end
