# 設定値。今は retention_years（保存期限の年数）だけ。
class CreateSettings < ActiveRecord::Migration[8.1]
  def change
    create_table :settings, id: :uuid do |t|
      t.string :key, null: false
      t.string :value, null: false
      t.timestamps
    end
    add_index :settings, :key, unique: true
  end
end
