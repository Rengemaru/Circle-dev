class CreateCircles < ActiveRecord::Migration[8.1]
  def change
    create_table :circles, id: :uuid do |t|
      t.string :name, null: false
      t.string :short_name, limit: 10 # 略称（10字まで、空でもよい）。部室借用誓約書の本文に使う。空なら団体名
      t.string :room_number
      t.string :status, null: false, default: "active"
      t.timestamps
    end
    add_index :circles, :name
  end
end
