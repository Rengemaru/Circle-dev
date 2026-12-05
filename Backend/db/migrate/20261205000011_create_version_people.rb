# 版の中の「人が並ぶ部分」の1人1行。アカウントを消すと user_id だけ空になる。
class CreateVersionPeople < ActiveRecord::Migration[8.1]
  def change
    create_table :version_people, id: :uuid do |t|
      t.references :document_version, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.string :list, null: false
      t.integer :position, null: false
      t.references :user, type: :uuid, foreign_key: { on_delete: :nullify }
      t.string :student_id
      t.string :name
      t.jsonb :extra, null: false, default: {}
      t.boolean :anonymized, null: false, default: false
      t.timestamps
    end
    add_index :version_people, [ :document_version_id, :list, :position ]
  end
end
