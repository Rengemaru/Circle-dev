class CreateCircleBlocks < ActiveRecord::Migration[8.1]
  def change
    create_table :circle_blocks, id: :uuid do |t|
      t.references :circle, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :blocked_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :circle_blocks, [ :circle_id, :user_id ], unique: true
  end
end
