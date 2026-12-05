# 書類。kind は DB の選択肢として固定しない（種類を足すときに DB を変えなくて済むように）。
class CreateDocuments < ActiveRecord::Migration[8.1]
  def change
    create_table :documents do |t|
      t.references :circle, null: false, foreign_key: true
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :kind, null: false
      t.references :event, foreign_key: { on_delete: :nullify }
      t.jsonb :autosave
      t.references :autosave_author, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :autosave_at
      t.datetime :confirmed_at
      t.timestamps
    end
    add_index :documents, [ :circle_id, :kind ]
  end
end
