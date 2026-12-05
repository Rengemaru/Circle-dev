# 利用者。全体の管理者の印は持たない（サーバーの設定 SUPER_ADMIN_EMAILS で決める）。
# 学部・学科と学年も持たない（学生番号から引く）。
# id は全部の表で UUID（PostgreSQL の gen_random_uuid() で作る）。ひも（…_id）も UUID。
class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users, id: :uuid do |t|
      t.string :entra_oid, null: false
      t.string :email, null: false
      t.string :student_id # 学生番号を取り出せない人（教職員など）は空
      t.string :name
      t.string :phone
      t.integer :graduation_year
      t.boolean :keep_after_graduation
      t.datetime :suspended_at
      t.timestamps

      t.check_constraint "student_id ~ '^[0-9]{7}$'", name: "users_student_id_format"
    end
    add_index :users, :entra_oid, unique: true
    add_index :users, :student_id, unique: true
    add_index :users, :email
  end
end
