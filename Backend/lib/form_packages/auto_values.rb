module FormPackages
  # 書類に自動で入る値の「入口で許す、いちばん長い値」（TASK_22）。PdfCheck が、これが全部の版の欄に 8pt までで入るかを確かめる。
  #
  # 自動で入る値は、部員が書類の画面で直せない（直せても、保存のたびにサーバーが入れ直す）。
  # 欄に入らないと書類が保存できなくなるので、値の出どころ（入口の上限 InputLimits と学部・学科の対応表）の側で止め、
  # その止め方で足りているかを、まとまりの検査で確かめる。
  #
  #   AutoValues.new.for_definition(definition)
  #   # => { "circle_name" => { nil => [ [値, 説明], ... ] }, "officers" => { "name" => [ ... ], ... }, ... }
  #   1つの値の項目は nil の下に、並びの項目は列の名前の下に、確かめる値を並べる。
  class AutoValues
    FULL_WIDTH = PdfCheck::FULL_WIDTH

    # departments … { "faculty" => [短い名前, ...], "department" => [...] }。テストではわざと長い名前を渡す
    def initialize(departments: Department.form_names)
      @departments = departments
    end

    def for_definition(definition)
      values = {}
      definition.auto.each { |key, source| add_source(values, key, source) }
      definition.fields.each do |field|
        key = field["key"].to_s
        case field["type"]
        when "person"
          Array(field["parts"]).each { |part| values["#{key}_#{part}"] = { nil => person_part(part.to_s) } }
        when "roster", "member_list"
          values[key] = Array(field["columns"]).to_h { |column| [ column.to_s, list_column(column.to_s) ] }
        when "advisor"
          values[key] = { nil => [ full(InputLimits::PERSON_NAME, "顧問の氏名") ] }
        end
      end
      values
    end

    private

    def add_source(values, key, source)
      case Catalog::SOURCES[source]
      when :person
        Catalog::PERSON_PARTS.each { |part| values["#{key}_#{part}"] = { nil => person_part(part) } }
      when :scalar
        found = scalar(source)
        values[key] = { nil => found } if found
      end
    end

    def scalar(source)
      case source
      when "circle.name" then [ full(InputLimits::CIRCLE_NAME, "団体名") ]
      when "circle.short_name" then [ full(Circle.columns_hash["short_name"].limit || 10, "略称") ]
      when "circle.room_number" then [ full(InputLimits::ROOM_NUMBER, "部室番号") ]
      when "circle.advisor" then [ full(InputLimits::PERSON_NAME, "顧問の氏名") ]
      end
    end

    def person_part(part)
      case part
      when "faculty", "department"
        label = part == "faculty" ? "学部" : "学科"
        Array(@departments[part]).map { |name| [ name, "対応表の書類に書く#{label}名「#{name}」" ] }
      when "student_id" then [ [ "9" * 7, "学生番号（7桁）" ] ]
      when "name" then [ full(InputLimits::PERSON_NAME, "氏名") ]
      when "phone" then phones
      else []
      end
    end

    # 名簿の列。役員の行（circle.officer_rows）は、position に顧問の職名か学生番号、role にその他の役名が入る
    def list_column(column)
      case column
      when "student_id", "name", "phone" then person_part(column)
      when "position" then [ full(InputLimits::ADVISOR_TITLE, "顧問の職名"), [ "9" * 7, "学生番号（7桁）" ] ]
      when "role" then [ full(InputLimits::OFFICER_TITLE, "その他の役名") ]
      else []
      end
    end

    def full(length, label) = [ FULL_WIDTH * length, "#{label}の上限 #{length} 字（全角）" ]

    # 区切りごとに一番長い桁（5桁）と、全体で一番長い形（13字）
    def phones
      n = InputLimits::PHONE_PART_DIGITS
      [ "#{'0' * n}-#{'0' * n}-0", "0-#{'0' * n}-#{'0' * n}", "#{'0' * n}-0-#{'0' * n}" ].map { |phone| [ phone, "電話番号の一番長い形「#{phone}」" ] }
    end
  end
end
