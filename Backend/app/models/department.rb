# 学部・学科の対応表（config/departments.yml）を引く。DB には持たない（Notion「DB 設計」§3）。
# 学生番号の最初の2桁から、学部名と学科名を返す。対応表にない番号は nil。
class Department
  CODE_FORMAT = /\A[0-9]{2}\z/

  class << self
    # テストでは table= で差し替える。
    attr_writer :table

    def table
      @table ||= Rails.application.config_for(:departments).to_h.transform_keys(&:to_s)
    end

    def find(code)
      code = code.to_s
      return nil unless CODE_FORMAT.match?(code)

      entry = table[code]
      return nil if entry.nil?

      entry = entry.to_h.transform_keys(&:to_s)
      { code: code, faculty: entry["faculty"], department: entry["department"] }
    end
  end
end
