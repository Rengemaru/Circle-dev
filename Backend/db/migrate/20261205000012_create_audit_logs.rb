# 操作の記録。追記だけなので created_at だけを持つ（書き換えと削除はモデルで止める）。
class CreateAuditLogs < ActiveRecord::Migration[8.1]
  def change
    create_table :audit_logs, id: :uuid do |t|
      t.references :actor, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :actor_name
      t.references :circle, type: :uuid, foreign_key: { on_delete: :nullify } # 全体の操作は空
      t.string :action, null: false
      t.string :target_type
      t.uuid :target_id
      t.jsonb :detail, null: false, default: {}
      t.string :operator_name # 全体の管理者の強い操作のときだけ入る（自己申告）
      t.datetime :created_at, null: false
    end
    add_index :audit_logs, [ :target_type, :target_id ]
    add_index :audit_logs, :created_at
  end
end
