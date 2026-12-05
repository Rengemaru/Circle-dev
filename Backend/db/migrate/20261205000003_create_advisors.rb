# 顧問。ログインしない。サークルごとに複数。
class CreateAdvisors < ActiveRecord::Migration[8.1]
  def change
    create_table :advisors, id: :uuid do |t|
      t.references :circle, type: :uuid, null: false, foreign_key: true
      t.string :name, null: false
      t.string :title
      t.string :phone
      t.integer :position, null: false, default: 0
      t.timestamps
    end
  end
end
