# 書類の版。書き換えない・消さない（モデルで止める）。
# 書類そのものを消すとき（保存期限）だけ、DB が一緒に消す。
class CreateDocumentVersions < ActiveRecord::Migration[8.1]
  def change
    create_table :document_versions, id: :uuid do |t|
      t.references :document, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.integer :number, null: false
      t.string :kind, null: false
      t.jsonb :content, null: false, default: {}
      t.text :message
      t.string :template_set, null: false # 様式の版の名前（v1 など）
      t.references :author, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :author_name
      t.timestamps
    end
    add_index :document_versions, [ :document_id, :number ], unique: true
  end
end
