# 行事。name・start_at・end_at は一覧と検索のための写し（正は書類の最新の版）。
class CreateEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :events do |t|
      t.references :circle, null: false, foreign_key: true
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :name
      t.datetime :start_at
      t.datetime :end_at
      t.timestamps
    end
  end
end
