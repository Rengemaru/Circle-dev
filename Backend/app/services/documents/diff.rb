module Documents
  # 2つの版の違いを、その場で作る（保存しない）。
  #
  #   Documents::Diff.new(前の版の種類, 前の版の内容, 後の版の種類, 後の版の内容).sections
  #   前の版がないとき（最初の版を見るとき）は、種類と内容に nil を渡す → 全部「増えた」になる
  #
  # 書類の内容を、定義ファイルの順に全部並べる。項目ごとに行に直し、行ごとに印を付ける：
  #   same ＝ そのまま、added ＝ 増えた、removed ＝ 消えた
  # 値が1つの項目は1行。名簿は1人1行、予定表は1つの予定が1行、お金の表は費目ごとに1行、文章は改行ごとに1行。
  # 行の足し引きは、順番を保ったまま共通の行をできるだけ多く残す比べ方（LCS）で出す。
  #
  # 返す形：
  #   [ { title: セクションの題, fields: [ { field:, label:, status:, lines: [ { status:, text: } ] } ] } ]
  #   項目の status は same / changed / added（前は空）/ removed（後は空）
  #
  # 2つの版で定義ファイルの版が違うときは、それぞれの版の定義ファイルで行に直してから比べる。
  # 後の版にない欄は、同じ題のセクションの最後（なければ一番最後）に「消えた」として出す。
  # 「匿名」になった人は、Snapshot.read が氏名を「匿名」にしてから渡すので、ここでも「匿名」と出る。
  class Diff
    AUTO_SECTION = "自動で入る項目".freeze
    COMPUTED_SECTION = "自動の計算".freeze
    SOURCE_LABELS = {
      "circle.name" => "団体名", "circle.short_name" => "団体名（略称）", "circle.room_number" => "部室番号",
      "circle.advisor" => "顧問", "circle.president" => "代表者（部長）", "me" => "作った人", "today" => "日付"
    }.freeze
    SEPARATOR = "　".freeze

    def initialize(from_kind, from_data, to_kind, to_data)
      @from = from_kind ? entries(from_kind, from_data) : []
      @to = entries(to_kind, to_data)
    end

    def sections
      before = @from.index_by { |entry| entry[:field] }
      merged = @to.map { |entry| compare(entry, before.delete(entry[:field])&.fetch(:lines) || []) }
      before.each_value { |entry| insert_removed(merged, compare(entry.merge(lines: []), entry[:lines])) }
      merged.group_by { |entry| entry[:section] }.map do |title, fields|
        { title: title, fields: fields.map { |entry| entry.except(:section) } }
      end
    end

    # 違いのある項目の数
    def changed_count = sections.sum { |section| section[:fields].count { |field| field[:status] != "same" } }

    # 行の並び2つを比べて、行ごとに印を付ける
    def self.lines(before, after)
      table = Array.new(before.size + 1) { Array.new(after.size + 1, 0) }
      (before.size - 1).downto(0) do |i|
        (after.size - 1).downto(0) do |j|
          table[i][j] = before[i] == after[j] ? table[i + 1][j + 1] + 1 : [ table[i + 1][j], table[i][j + 1] ].max
        end
      end
      result = []
      i = j = 0
      while i < before.size && j < after.size
        if before[i] == after[j]
          result << { status: "same", text: before[i] }
          i += 1
          j += 1
        elsif table[i + 1][j] >= table[i][j + 1]
          result << { status: "removed", text: before[i] }
          i += 1
        else
          result << { status: "added", text: after[j] }
          j += 1
        end
      end
      result.concat(before[i..].map { |text| { status: "removed", text: text } })
      result.concat(after[j..].map { |text| { status: "added", text: text } })
    end

    private

    def compare(entry, before)
      after = entry[:lines]
      status = if before == after then "same"
      elsif before.empty? then "added"
      elsif after.empty? then "removed"
      else "changed"
      end
      entry.merge(status: status, lines: self.class.lines(before, after))
    end

    # 後の版にない欄を、同じ題のセクションの最後に入れる
    def insert_removed(merged, entry)
      index = merged.rindex { |other| other[:section] == entry[:section] }
      index ? merged.insert(index + 1, entry) : merged.push(entry)
    end

    # 1つの版の内容を、項目ごとの行に直す → [ { section:, field:, label:, lines: [文字] } ]
    def entries(kind, data)
      data ||= {}
      list = kind.definition.auto.map { |key, source| entry(AUTO_SECTION, key, SOURCE_LABELS.fetch(source, key), auto_lines(key, source, data)) }
      kind.fields_with_sections.each do |section, field|
        list << entry(section["title"].to_s, field["key"], field["label"], field_lines(field, data))
      end
      labels = kind.definition.fields.to_h { |field| [ field["key"].to_s, field["label"].to_s ] }
      kind.definition.computed.each do |key, spec|
        list << entry(COMPUTED_SECTION, key, computed_label(spec, labels), computed_lines(key, spec, data))
      end
      list
    end

    def entry(section, field, label, lines) = { section: section, field: field.to_s, label: label.to_s, lines: lines }

    def auto_lines(key, source, data)
      return scalar_lines(data[key]) unless FormPackages::Catalog::SOURCES[source] == :person

      person_lines(key, FormPackages::Catalog::PERSON_PARTS, data)
    end

    def field_lines(field, data)
      key = field["key"].to_s
      case field["type"]
      when "textarea" then data[key].to_s.split(/\r?\n/).reject(&:blank?)
      when "checkboxes" then Array(data[key]).map(&:to_s).reject(&:blank?)
      when "person" then person_lines(key, Array(field["parts"]), data)
      when "member_list", "roster" then row_lines(data[key], Array(field["columns"]))
      when "daily_schedule" then schedule_lines(key, field, data)
      when "money_table" then money_lines(key, field, data)
      else scalar_lines(data[key])
      end
    end

    def scalar_lines(value) = value.to_s.blank? ? [] : [ value.to_s ]

    def person_lines(key, parts, data)
      parts.filter_map do |part|
        value = data["#{key}_#{part}"]
        "#{Validator::PART_LABELS.fetch(part, part)}：#{value}" if value.present?
      end
    end

    # 名簿：1人1行。列は定義ファイルの columns の順（空の行は出さない）
    def row_lines(rows, columns)
      Array(rows).filter_map do |row|
        next unless row.is_a?(Hash)

        text = columns.filter_map { |column| row[column].presence&.to_s }.join(SEPARATOR)
        text.presence
      end
    end

    def schedule_lines(key, field, data)
      (1..field["max_days"].to_i).flat_map do |day|
        Array(data["#{key}_day#{day}"]).filter_map do |row|
          next unless row.is_a?(Hash)

          text = FormPackages::Catalog::SCHEDULE_COLUMNS.filter_map { |column| row[column].presence&.to_s }.join(SEPARATOR)
          "#{day}日目#{SEPARATOR}#{text}" if text.present?
        end
      end
    end

    def money_lines(key, field, data)
      lines = Array(field["items"]).filter_map do |item, label|
        money_line(label, data["#{key}_#{item}_amount"], data["#{key}_#{item}_detail"], data["#{key}_#{item}_funding"])
      end
      lines << money_line("収入", data["#{key}_income_amount"], data["#{key}_income_detail"], nil) if field["income"]
      lines << money_line("合計", data["#{key}_total"], nil, nil)
      lines.compact
    end

    def money_line(label, amount, detail, funding)
      parts = [ amount.to_s.present? ? yen(amount) : nil, detail.presence&.to_s, Array(funding).reject(&:blank?).join("・").presence ].compact
      "#{label}：#{parts.join(SEPARATOR)}" if parts.any?
    end

    def yen(amount) = amount.is_a?(Integer) ? "#{amount.to_fs(:delimited)}円" : amount.to_s

    def computed_label(spec, labels)
      case spec["calc"]
      when "count" then "#{labels.fetch(spec['of'].to_s, spec['of'])}の人数"
      when "duration" then "#{labels.fetch(spec['from'].to_s, spec['from'])}から#{labels.fetch(spec['to'].to_s, spec['to'])}までの長さ"
      when "fiscal_year" then "年度"
      else spec["calc"].to_s
      end
    end

    def computed_lines(key, spec, data)
      return scalar_lines(data[key]) unless spec["calc"] == "duration"

      days, hours, minutes = data.values_at("#{key}_days", "#{key}_hours", "#{key}_minutes")
      return [ "#{days}日間" ] if days.present?

      hours.present? || minutes.present? ? [ "#{hours.presence || 0}時間#{minutes.presence || 0}分" ] : []
    end
  end
end
