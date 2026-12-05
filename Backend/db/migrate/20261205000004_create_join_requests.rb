# 入部申請。却下も残す。申請した人のアカウントが消えると一緒に消える。
class CreateJoinRequests < ActiveRecord::Migration[8.1]
  def change
    create_table :join_requests do |t|
      t.references :circle, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.string :status, null: false, default: "pending"
      t.references :decided_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :decided_at
      t.timestamps
    end
    add_index :join_requests, [ :circle_id, :user_id ]
  end
end
