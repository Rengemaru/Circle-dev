# 自動保存の控えが、どの版から書き始めたか（その版の番号。まだ版がなければ 0）。
# 控えの元の版が最後の版と違うときは、その控えで保存・確定すると 409（後の版を黙って上書きしない）。
# 開発者の承認・2026-12-06（TASK_19）。
#
# 今ある控えは、元の版が分からないので、今の最後の版の番号を入れる（それまでどおり保存できる）。
class AddAutosaveBaseVersionToDocuments < ActiveRecord::Migration[8.1]
  def up
    add_column :documents, :autosave_base_version, :integer

    execute <<~SQL.squish
      UPDATE documents
      SET autosave_base_version = COALESCE(
        (SELECT MAX(number) FROM document_versions WHERE document_versions.document_id = documents.id), 0)
      WHERE autosave IS NOT NULL
    SQL
  end

  def down
    remove_column :documents, :autosave_base_version
  end
end
