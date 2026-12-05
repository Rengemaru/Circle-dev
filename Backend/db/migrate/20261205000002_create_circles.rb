class CreateCircles < ActiveRecord::Migration[8.1]
  def change
    create_table :circles, id: :uuid do |t|
      t.string :name, null: false
      t.string :room_number
      t.string :status, null: false, default: "active"
      t.timestamps
    end
    add_index :circles, :name
  end
end
