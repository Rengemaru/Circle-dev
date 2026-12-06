# 学部・学科の対応表（config/departments.yml）を引く。DB には持たない（Notion「DB 設計」§3）。
# 学生番号の最初の2桁から、学部名と学科名を返す。対応表にない番号は nil。
#
# 名前は2つずつある（開発者の決定・2026-12-06 TASK_22）：
#   find    … 画面で見せる名前（faculty: "工学部" など）。登録・プロフィールの画面と GET /departments/:code
#   on_form … 書類に書く短い名前（faculty: "工" など。様式に「学部」「学科」が印字済み）。書類に自動で入れるとき
class Department
  CODE_FORMAT = /\A[0-9]{2}\z/

  class << self
    # テストでは table= で差し替える。
    attr_writer :table

    def table
      @table ||= Rails.application.config_for(:departments).to_h.transform_keys(&:to_s)
    end

    def find(code)
      entry = entry(code)
      entry && { code: code.to_s, faculty: entry["faculty"], department: entry["department"] }
    end

    def on_form(code)
      entry = entry(code)
      entry && { code: code.to_s, faculty: entry["faculty_short"], department: entry["department_short"] }
    end

    # 書類に書く短い名前の一覧（form_packages:check が、全部の版の欄に入るかを確かめる）
    def form_names
      entries = table.values.map { |entry| entry.to_h.transform_keys(&:to_s) }
      { "faculty" => entries.map { |e| e["faculty_short"].to_s }.uniq, "department" => entries.map { |e| e["department_short"].to_s }.uniq }
    end

    private

    def entry(code)
      code = code.to_s
      return nil unless CODE_FORMAT.match?(code)

      table[code]&.to_h&.transform_keys(&:to_s)
    end
  end
end
