# 設定値。今は retention_years（保存期限の年数。初期値 5。db/seeds.rb で入れる）だけ。
class Setting < ApplicationRecord
  validates :key, presence: true, uniqueness: true
  validates :value, presence: true

  def self.retention_years
    Integer(find_by!(key: "retention_years").value)
  end
end
