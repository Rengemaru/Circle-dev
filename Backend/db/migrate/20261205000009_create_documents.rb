# 書類。kind は DB の選択肢として固定しない（種類を足すときに DB を変えなくて済むように）。
class CreateDocuments < ActiveRecord::Migration[8.1]
  def change
    create_table :documents, id: :uuid do |t|
      t.references :circle, type: :uuid, null: false, foreign_key: true
      t.references :created_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :kind, null: false
      t.references :event, type: :uuid, foreign_key: { on_delete: :nullify }
      t.jsonb :autosave
      t.references :autosave_author, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :autosave_at
      t.datetime :confirmed_at
      t.timestamps
    end
    add_index :documents, [ :circle_id, :kind ]
  end
end
