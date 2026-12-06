module Documents
  # 記入内容が、定義ファイルの決まりと、様式の枠に合っているかを確かめる。
  #
  #   validator = Documents::Validator.new(kind, data)
  #   validator.errors    … 保存でも確定でも通さないもの（文字数、行数、日数、金額、選択肢、部員でない人、枠に入らない）
  #   validator.missing   … 入力もれ（必須なのに空）。保存はできるが、確定はできない（開発者の決定・2026-12-05）
  #
  # errors の1件は { field:, code:, message: }。枠に入らないときは FormPdf::ContentError の details をそのまま足す
  # （code は too_long / too_many_rows など。row・column・template・sheet が付くことがある）。
  # 自動で入る欄（団体名・顧問・代表者・役員の一覧など）のときは auto: true と source（値の出どころ。例：circle.name）も付く。
  # missing の1件は { section:, field:, label: }（入力画面の点の印と、確認画面の「直しに行く」に使う）。
  class Validator
    PART_LABELS = { "faculty" => "学部", "department" => "学科", "student_id" => "学生番号", "name" => "氏名", "phone" => "電話番号" }.freeze

    # member_student_ids は、在籍中の部員の学生番号。渡すと、部員から1人選ぶ欄（person）の学生番号を確かめる
    def initialize(kind, data, member_student_ids: nil)
      @kind = kind
      @data = data
      @member_student_ids = member_student_ids
    end

    def errors
      @errors ||= begin
        found = @kind.fields_with_sections.flat_map { |_section, field| field_errors(field) }
        found.empty? ? layout_errors : found
      end
    end

    def missing
      @missing ||= @kind.fields_with_sections.flat_map do |section, field|
        next [] unless field["required"] && FormPdf::Condition.match?(section["when"], @data)

        missing_outputs(field).map { |name, label| { section: section["title"], field: name, label: label } }
      end
    end

    # 確定のときの 422 の details（入力もれを、エラーと同じ形にしたもの）
    def missing_errors
      missing.map { |item| detail(item[:field], :blank, "#{item[:label]}を入力してください") }
    end

    private

    def detail(field, code, message, **rest) = { field: field.to_s, code: code.to_s, message: message, **rest }

    # 必須の欄が出す項目のうち、空のもの → [ [項目名, 画面に出す名前], ... ]
    def missing_outputs(field)
      key = field["key"].to_s
      label = field["label"].to_s
      case field["type"]
      when "person"
        Array(field["parts"]).filter_map { |part| [ "#{key}_#{part}", "#{label}（#{PART_LABELS.fetch(part, part)}）" ] if @data["#{key}_#{part}"].blank? }
      else
        @data[key].blank? ? [ [ key, label ] ] : []
      end
    end

    def field_errors(field)
      key = field["key"].to_s
      label = field["label"].to_s
      case field["type"]
      when "text", "textarea", "advisor" then text_errors(key, label, @data[key], field["max_length"])
      when "number" then number_errors(key, label, @data[key], field["min"], field["max"])
      when "date", "datetime" then time_errors(key, label, @data[key])
      when "select" then select_errors(key, label, @data[key], field["options"])
      when "checkboxes" then checkbox_errors(key, label, @data[key], field["options"])
      when "person" then person_errors(key, label, field)
      when "member_list" then member_errors(key, label, @data[key])
      when "daily_schedule" then schedule_errors(key, label, field)
      when "money_table" then money_errors(key, label, field)
      else []
      end
    end

    def text_errors(key, label, value, max_length)
      return [] if value.nil?
      return [ detail(key, :invalid, "#{label}は文字で入力してください") ] unless value.is_a?(String)
      return [] unless max_length.is_a?(Integer) && value.length > max_length

      [ detail(key, :too_long, "#{label}は#{max_length}字までです（今は#{value.length}字）") ]
    end

    def number_errors(key, label, value, min, max)
      return [] if value.nil?
      return [ detail(key, :invalid, "#{label}は数字で入力してください") ] unless value.is_a?(Integer)
      return [ detail(key, :out_of_range, "#{label}は#{min}以上にしてください") ] if min.is_a?(Numeric) && value < min
      return [ detail(key, :out_of_range, "#{label}は#{max}までです") ] if max.is_a?(Numeric) && value > max

      []
    end

    def time_errors(key, label, value)
      return [] if value.blank? || Calculations.time(value)

      [ detail(key, :invalid, "#{label}の日付の形が違います") ]
    end

    def select_errors(key, label, value, options)
      return [] if value.blank? || Array(options).map(&:to_s).include?(value.to_s)

      [ detail(key, :inclusion, "#{label}は、選択肢から選んでください") ]
    end

    def checkbox_errors(key, label, value, options)
      return [] if value.nil?
      return [] if value.is_a?(Array) && (value.map(&:to_s) - Array(options).map(&:to_s)).empty?

      [ detail(key, :inclusion, "#{label}は、選択肢から選んでください") ]
    end

    # 選べるのは在籍中の部員だけ。学部・学科・電話番号は手で直せるので、文字かどうかだけ見る（長さは枠に入るかで確かめる）
    def person_errors(key, label, field)
      found = Array(field["parts"]).flat_map do |part|
        text_errors("#{key}_#{part}", "#{label}（#{PART_LABELS.fetch(part, part)}）", @data["#{key}_#{part}"], nil)
      end
      student_id = @data["#{key}_student_id"]
      if found.empty? && @member_student_ids && student_id.present? && @member_student_ids.exclude?(student_id)
        found << detail("#{key}_student_id", :not_member, "#{label}は、在籍中の部員から選んでください")
      end
      found
    end

    # 載せられるのは、候補（そのサークルに登録されている人）だけ
    def member_errors(key, label, rows)
      return [] if rows.nil?
      return [ detail(key, :invalid, "#{label}の形が違います") ] unless rows.is_a?(Array)

      rows.each_with_index.filter_map do |row, index|
        next if row.is_a?(Hash) && row["user_id"].present?

        detail(key, :not_member, "#{label}の#{index + 1}行目は、選べる部員ではありません", row: index + 1)
      end
    end

    def schedule_errors(key, label, field)
      found = []
      days = Calculations.day_count(@data[field["from"]], @data[field["to"]])
      if Calculations.time(@data[field["from"]]) && Calculations.time(@data[field["to"]]) && days.nil?
        found << detail(field["to"], :before_start, "終了は、開始より後にしてください")
      elsif days && days > field["max_days"].to_i
        found << detail(field["to"], :too_many_days, "#{label}は#{field['max_days']}日までです（今は#{days}日）")
      end
      (1..field["max_days"].to_i).each { |day| found.concat(schedule_day_errors("#{key}_day#{day}", "#{label}の#{day}日目", field, day, days)) }
      found
    end

    def schedule_day_errors(name, label, field, day, days)
      rows = @data[name]
      return [] if rows.blank?
      return [ detail(name, :invalid, "#{label}の形が違います") ] unless rows.is_a?(Array) && rows.all?(Hash)
      # 開始が空のうち（複製の直後など）は日数が分からないので、日程の外とは言わない（開発者の決定・2026-12-06 TASK_23）。
      # 開始と終了が入れば、日数より後の日の行は日程の外になる
      return [ detail(name, :out_of_range, "#{label}は、行事の日程の外です") ] if Calculations.time(@data[field["from"]]) && day > (days || 1)

      max_rows = Array(field["max_rows"])[day - 1]
      found = []
      found << detail(name, :too_many_rows, "#{label}は#{max_rows}行までです（今は#{rows.size}行）") if max_rows.is_a?(Integer) && rows.size > max_rows
      rows.each_with_index do |row, index|
        FormPackages::Catalog::SCHEDULE_COLUMNS.each do |column|
          limit = field["max_length"].is_a?(Hash) ? field["max_length"][column] : nil
          text_errors(name, "#{label}の#{index + 1}行目", row[column], limit).each { |error| found << error.merge(row: index + 1, column: column) }
        end
      end
      found
    end

    def money_errors(key, label, field)
      lengths = field["max_length"].is_a?(Hash) ? field["max_length"] : {}
      found = []
      Array(field["items"]).each do |item, item_label|
        found.concat(number_errors("#{key}_#{item}_amount", "#{label}の#{item_label}", @data["#{key}_#{item}_amount"], 0, field["max_amount"]))
        found.concat(text_errors("#{key}_#{item}_detail", "#{label}の#{item_label}の内訳", @data["#{key}_#{item}_detail"], lengths["detail"]))
        found.concat(checkbox_errors("#{key}_#{item}_funding", "#{label}の#{item_label}の財源", @data["#{key}_#{item}_funding"], field["funding"])) if field["funding"]
      end
      if field["income"]
        found.concat(number_errors("#{key}_income_amount", "#{label}の収入", @data["#{key}_income_amount"], 0, field["max_amount"]))
        found.concat(text_errors("#{key}_income_detail", "#{label}の収入の内訳", @data["#{key}_income_detail"], lengths["income_detail"]))
      end
      found
    end

    # 様式の枠に入るか。PDF を実際に組んでみて確かめる（保存はしない）
    # 自動で入る欄（部員が画面で直せない欄）のときは、auto: true と、値の出どころ source（circle.name など）を足す（TASK_22）
    def layout_errors
      FormPdf::Builder.new(kind: @kind.id, version: @kind.version, data: @data).render
      []
    rescue FormPdf::ContentError => e
      e.details.map do |detail|
        source = auto_sources[detail[:field].to_s]
        source ? detail.merge(auto: true, source: source) : detail
      end
    end

    # 自動で入る欄の項目名 → 値の出どころ（auto と、自動で並ぶ一覧 roster）
    def auto_sources
      @auto_sources ||= begin
        definition = @kind.definition
        sources = {}
        definition.auto.each do |key, source|
          if FormPackages::Catalog::SOURCES[source] == :person
            FormPackages::Catalog::PERSON_PARTS.each { |part| sources["#{key}_#{part}"] = "#{source}.#{part}" }
          else
            sources[key.to_s] = source
          end
        end
        definition.fields.each { |field| sources[field["key"].to_s] = field["source"] if field["type"] == "roster" }
        sources
      end
    end
  end
end
