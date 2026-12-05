# 所属。同じ人が同じサークルに在籍中（withdrawn_at が空）の行は1つだけ。
# 退部して入り直すと新しい行ができる。
class CreateMemberships < ActiveRecord::Migration[8.1]
  def change
    create_table :memberships, id: :uuid do |t|
      t.references :circle, type: :uuid, null: false, foreign_key: true
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :joined_at, null: false
      t.datetime :withdrawn_at
      t.string :entry_form, null: false, default: "not_yet"
      t.string :withdrawal_form, null: false, default: "not_applicable"
      t.timestamps
    end
    add_index :memberships, [ :circle_id, :user_id ], unique: true, where: "withdrawn_at IS NULL",
                                                      name: "index_memberships_one_active_per_user"
  end
end
