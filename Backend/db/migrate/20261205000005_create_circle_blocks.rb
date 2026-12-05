class CreateCircleBlocks < ActiveRecord::Migration[8.1]
  def change
    create_table :circle_blocks do |t|
      t.references :circle, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.references :blocked_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :circle_blocks, [ :circle_id, :user_id ], unique: true
  end
end
