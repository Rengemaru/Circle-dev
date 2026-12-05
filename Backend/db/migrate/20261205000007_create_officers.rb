# 役員。kind が部長か副部長の人が、そのサークルの管理者になる。
class CreateOfficers < ActiveRecord::Migration[8.1]
  def change
    create_table :officers do |t|
      t.references :circle, null: false, foreign_key: true
      t.references :membership, null: false, foreign_key: { on_delete: :cascade }
      t.string :kind, null: false
      t.string :title # kind が other のときの役名
      t.integer :position, null: false, default: 0
      t.timestamps
    end
    add_index :officers, [ :circle_id, :kind ]
  end
end
