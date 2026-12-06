module Documents
  # 書類の記入内容（配置データの項目名 → 値。sample.json と同じ形）を、定義ファイルにしたがって組み立てる。
  #
  #   content = Documents::Content.new(kind: DocumentKind.find("event_application"), circle:, user:)
  #   content.initial        … 作るとき。default と auto を埋める
  #   content.carry_over(元) … 複製のとき。元の内容を写し、いまは選べない人を外す
  #   content.build(入力)    … 自動保存・保存・確定のとき。画面から来た値に、サーバーが決める値を重ねる
  #
  # 画面から受け取るのは入力欄の項目だけ。次の項目は送られてきても捨てて、サーバーが入れ直す：
  #   - auto の項目と roster（自動で並ぶ一覧）… 保存・確定のたびに、その時点の値を取り直す（開発者の決定・2026-12-05）
  #   - computed（人数、日数、年度）、予定の「N日目の日付」、お金の合計
  # 部員を選ぶ欄（member_list）は、学生番号か user_id で候補から引き直し、学生番号の順に並べる。
  # 候補にいない人の行は user_id が空のまま残し、Validator が 422 にする。
  # 部員から1人選ぶ欄（person）は、学生番号が在籍中の部員のものかを Validator が確かめる。
  # 前の内容（previous）を渡すと、学生番号が変わった person 欄の学部・学科・電話番号を、選んだ部員の登録の値で入れ直す
  # （開発者の決定・2026-12-06 TASK_19。変わっていなければ、画面で直した値をそのまま使う）。
  #
  # document を渡すと、ほかの書類から引く初期値（event.◯◯ ＝ 行事の申請、previous.◯◯ ＝ 前の確定ずみ書類）も入る。
  class Content
    # 部員を選び直したときに、その人の登録から入れ直す部品（person 欄の parts のうち）
    REGISTERED_PARTS = %w[faculty department phone].freeze
    # 日付の部品。複製のときに空にする（開発者の決定・2026-12-06 TASK_23）
    DATE_TYPES = %w[date datetime].freeze

    def initialize(kind:, circle:, user:, document: nil)
      @kind = kind
      @definition = kind.definition
      @sources = Sources.new(circle:, user:, document:)
    end

    def initial = build({}, defaults: true)

    # 元の書類の内容を、この種類のこの版の形に写す（同じ名前の項目だけ引き継ぐ）。
    # 部員を選ぶ欄は、いま候補にいる人だけ残す。部員から1人選ぶ欄は、在籍中でなければ空にする。
    # 日付の欄（定義ファイルで type が date・datetime の欄。行事の開始・終了、提出日など）は空にする
    # （開発者の決定・2026-12-06 TASK_23）。行動予定の N日目の日付は開始から決まるので、一緒に空になる。
    # 場所・参加者・お金・行動予定の行（時刻と予定）はそのまま写す。
    def carry_over(source)
      data = build(source)
      @definition.fields.each do |field|
        key = field["key"].to_s
        case field["type"]
        when *DATE_TYPES
          data[key] = nil
        when "member_list"
          data[key] = data[key].select { |row| row.is_a?(Hash) && row["user_id"].present? } if data[key].is_a?(Array)
        when "person"
          student_id = data["#{key}_student_id"]
          Array(field["parts"]).each { |part| data["#{key}_#{part}"] = nil } if student_id.present? && member_student_ids.exclude?(student_id)
        end
      end
      build(data)
    end

    # 日付の欄 → [ { section:, field:, label: }, ... ]（複製で空にした欄。定義ファイルの並び順）
    def date_fields
      @kind.fields_with_sections.filter_map do |section, field|
        { section: section["title"], field: field["key"].to_s, label: field["label"].to_s } if DATE_TYPES.include?(field["type"])
      end
    end

    # 在籍中の部員の学生番号（部員から1人選ぶ欄の確かめに使う）
    def member_student_ids = members_by_student_id.keys

    # previous … 前の内容（控え → 最後の版 → 作ったときの内容）。自動保存・保存・確定のときに渡す
    def build(input, defaults: false, previous: nil)
      input = input.respond_to?(:to_unsafe_h) ? input.to_unsafe_h : input.to_h
      input = input.deep_stringify_keys
      data = {}
      @definition.fields.each { |field| data.merge!(field_values(field, input, defaults, previous)) }
      @definition.auto.each { |key, source| data.merge!(auto_values(key, source)) }
      @definition.fields.each { |field| data.merge!(derived_values(field, data)) }
      @definition.computed.each { |key, spec| data.merge!(Calculations.run(key, spec, data)) }
      data
    end

    private

    def field_values(field, input, defaults, previous)
      key = field["key"].to_s
      case field["type"]
      when "person" then person_values(field, key, input, defaults, previous)
      when "member_list" then { key => member_rows(field, input.key?(key) ? input[key] : default_value(field, defaults)) }
      when "roster" then { key => Array(@sources.resolve(field["source"])) }
      when "daily_schedule" then schedule_values(field, key, input)
      when "money_table" then money_values(field, key, defaults ? money_defaults(field, key).merge(input) : input)
      when "number" then { key => integer_or_raw(input.key?(key) ? input[key] : default_value(field, defaults)) }
      when "checkboxes" then { key => input.key?(key) ? input[key] : (default_value(field, defaults) || []) }
      else { key => input.key?(key) ? input[key] : default_value(field, defaults) }
      end
    end

    def default_value(field, defaults)
      return nil unless defaults && @sources.known?(field["default"])

      @sources.resolve(field["default"])
    end

    # 学生番号が在籍中の部員のものなら、氏名はその人の登録どおりにする（画面の値を信じない）。
    # 学部・学科・電話番号は、画面で直した値をそのまま使う。ただし前の内容から学生番号が変わったとき（ほかの人を選んだとき）は、
    # 選んだ部員の登録の値で入れ直す（電話番号は書類の内容の中にだけ入る。API 設計 §4）。
    # 部員でない学生番号は Validator が 422 にする。
    def person_values(field, key, input, defaults, previous)
      person = default_person(field, defaults)
      values = Array(field["parts"]).to_h do |part|
        name = "#{key}_#{part}"
        [ name, input.key?(name) ? input[name] : person[part] ]
      end
      student_id = values["#{key}_student_id"].to_s
      member = members_by_student_id[student_id]
      return values if member.nil?

      values["#{key}_name"] = member["name"] if values.key?("#{key}_name")
      if previous && previous["#{key}_student_id"].to_s != student_id
        registered = @sources.person(User.find_by(id: member["user_id"])) || {}
        values.each_key do |name|
          part = name.delete_prefix("#{key}_")
          values[name] = registered[part] if REGISTERED_PARTS.include?(part)
        end
      end
      values
    end

    # 初期値が event.◯◯ / previous.◯◯ のときは、元の書類の <項目名>_<part> を写す
    def default_person(field, defaults)
      return {} unless defaults

      data, source_key = @sources.record(field["default"])
      return Array(field["parts"]).to_h { |part| [ part, data["#{source_key}_#{part}"] ] } if data

      value = default_value(field, defaults)
      value.is_a?(Hash) ? value : {}
    end

    # お金の表の初期値（event.budget など）：元の書類の同じ費目の金額と内訳、収入を写す
    def money_defaults(field, key)
      data, source_key = @sources.record(field["default"])
      return {} if data.nil?

      names = Array(field["items"]&.keys).flat_map { |item| [ "#{item}_amount", "#{item}_detail", ("#{item}_funding" if field["funding"]) ] }
      names += %w[income_amount income_detail] if field["income"]
      names.compact.to_h { |name| [ "#{key}_#{name}", data["#{source_key}_#{name}"] ] }.compact
    end

    def members_by_student_id
      @members_by_student_id ||= Array(@sources.resolve("circle.members")).index_by { |row| row["student_id"] }
    end

    # 行は { "student_id" } か { "user_id" } で受け取り、候補から引き直す（氏名は画面の値を信じない）
    def member_rows(field, rows)
      return rows unless rows.nil? || rows.is_a?(Array)

      candidates = Array(field["candidates"]).flat_map { |source| Array(@sources.resolve(source)) }
      by_user = candidates.index_by { |row| row["user_id"] }
      by_student = candidates.index_by { |row| row["student_id"] }
      resolved = Array(rows).filter_map do |row|
        next nil if row.blank?
        next { "user_id" => nil, "student_id" => nil, "name" => row.to_s } unless row.is_a?(Hash)

        row = row.stringify_keys
        by_user[row["user_id"]] || by_student[row["student_id"].to_s] ||
          { "user_id" => nil, "student_id" => row["student_id"]&.to_s, "name" => row["name"]&.to_s }
      end
      resolved.uniq { |row| row["user_id"] || row }.sort_by { |row| [ row["user_id"] ? 0 : 1, row["student_id"].to_s ] }
    end

    def schedule_values(field, key, input)
      (1..field["max_days"].to_i).to_h do |day|
        name = "#{key}_day#{day}"
        rows = input[name]
        rows = Array(rows).filter_map { |row| schedule_row(row) } if rows.nil? || rows.is_a?(Array)
        [ name, rows ]
      end
    end

    def schedule_row(row)
      return row unless row.is_a?(Hash)

      row = row.stringify_keys.slice(*FormPackages::Catalog::SCHEDULE_COLUMNS)
      row.values.all?(&:blank?) ? nil : row
    end

    def money_values(field, key, input)
      values = {}
      Array(field["items"]&.keys).each do |item|
        values["#{key}_#{item}_amount"] = integer_or_raw(input["#{key}_#{item}_amount"])
        values["#{key}_#{item}_detail"] = input["#{key}_#{item}_detail"]
        values["#{key}_#{item}_funding"] = input["#{key}_#{item}_funding"] || [] if field["funding"]
      end
      if field["income"]
        values["#{key}_income_amount"] = integer_or_raw(input["#{key}_income_amount"])
        values["#{key}_income_detail"] = input["#{key}_income_detail"]
      end
      values
    end

    def auto_values(key, source)
      value = @sources.resolve(source)
      return { key => value } unless FormPackages::Catalog::SOURCES[source] == :person

      FormPackages::Catalog::PERSON_PARTS.to_h { |part| [ "#{key}_#{part}", value&.dig(part) ] }
    end

    # 部品の中で計算するもの：予定の「N日目の日付」と、お金の合計
    def derived_values(field, data)
      key = field["key"].to_s
      case field["type"]
      when "daily_schedule" then Calculations.schedule_dates(key, field, data)
      when "money_table" then { "#{key}_total" => Calculations.money_total(key, field, data) }
      else {}
      end
    end

    # 数字の欄は整数にそろえる。数字に読めない値はそのまま残し、Validator が 422 にする
    def integer_or_raw(value)
      return nil if value.nil? || value == ""
      return value if value.is_a?(Integer)

      Integer(value.to_s, 10, exception: false) || value
    end
  end
end
