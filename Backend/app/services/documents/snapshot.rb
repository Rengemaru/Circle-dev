module Documents
  # 記入内容を、版（document_versions）と「版の中の人」（version_people）に分けて持ち、読むときに元の形へ戻す。
  #
  # DB 設計のとおり、人が並ぶ部分（参加者、全部員、新入部員、退部者、役員、責任者、代表者）は content に入れず、
  # 1人1行で version_people に持つ（卒業した人を後から「匿名」にできるようにするため）。
  #
  #   定義ファイルの項目                    version_people.list
  #   member_list / roster の key           key と同じ名前（members だけは all_members）
  #   person の key、auto の「1人」の key   key と同じ名前（responsible、representative）
  #
  # list の名前が VersionPerson にない項目は、分けずに content に入れたままにする。
  # extra の中の _ で始まる項目は、確定のときの動きの控え（ConfirmActions）で、記入内容には戻さない。
  module Snapshot
    LIST_ALIASES = { "members" => "all_members" }.freeze
    ROW_COLUMNS = %w[user_id student_id name].freeze
    ANONYMOUS = "匿名".freeze

    module_function

    # 定義ファイルから、人が並ぶ項目を引く → { 項目の頭の名前 => { list:, type: :list か :person, parts:, rows: } }
    def people_keys(kind)
      keys = {}
      kind.definition.fields.each do |field|
        case field["type"]
        when "member_list" then keys[field["key"].to_s] = { type: :list }
        # 役職で決まった行に並べる一覧は、最後の行が空でも行数を変えない
        when "roster" then keys[field["key"].to_s] = { type: :list, rows: field["source"] == "circle.officer_rows" ? Sources::OFFICER_ROWS : 0 }
        when "person" then keys[field["key"].to_s] = { type: :person, parts: Array(field["parts"]) }
        end
      end
      kind.definition.auto.each do |key, source|
        keys[key] = { type: :person, parts: FormPackages::Catalog::PERSON_PARTS } if FormPackages::Catalog::SOURCES[source] == :person
      end
      keys.each { |key, spec| spec[:list] = LIST_ALIASES.fetch(key, key) }
      keys.select { |_key, spec| VersionPerson.lists.key?(spec[:list]) }
    end

    # 版を1つ足す。annotations は { user_id => extra に足す控え }
    def write!(document, kind, data, attributes, annotations: {})
      content = data.dup
      rows = []
      people_keys(kind).each do |key, spec|
        if spec[:type] == :person
          values = spec[:parts].to_h { |part| [ part, content.delete("#{key}_#{part}") ] }
          rows << person_row(document, spec[:list], values) if values.values.any?(&:present?)
        else
          Array(content.delete(key)).each_with_index { |row, index| rows << list_row(spec[:list], row, index, annotations) if row.is_a?(Hash) }
        end
      end
      version = document.versions.create!(content: content, template_set: kind.version, **attributes)
      rows.each { |row| version.people.create!(row) }
      version
    end

    # 版の中身を、そのまま次の版に写す（確定の取り消しで使う）
    def copy!(document, source, attributes)
      version = document.versions.create!(content: source.content, template_set: source.template_set, **attributes)
      source.people.each do |person|
        version.people.create!(person.attributes.slice("list", "position", "user_id", "student_id", "name", "anonymized")
                                     .merge("extra" => person.extra.reject { |name, _| name.start_with?("_") }))
      end
      version
    end

    # 版から、記入内容（sample.json と同じ形）を組み立てる
    def read(kind, version)
      data = version.content.dup
      people = version.people.group_by(&:list)
      people_keys(kind).each do |key, spec|
        rows = people.fetch(spec[:list], [])
        if spec[:type] == :person
          person = rows.first
          spec[:parts].each { |part| data["#{key}_#{part}"] = person && person_part(person, part) }
        else
          list = Array.new([ rows.map(&:position).max.to_i, spec[:rows].to_i ].max)
          rows.each { |row| list[row.position - 1] = list_hash(row) }
          data[key] = list
        end
      end
      data
    end

    def person_row(document, list, values)
      user = values["student_id"].present? ? User.joins(:memberships).find_by(memberships: { circle_id: document.circle_id }, student_id: values["student_id"]) : nil
      { list: list, position: 1, user_id: user&.id, student_id: values["student_id"], name: values["name"],
        extra: values.except("student_id", "name").compact }
    end

    def list_row(list, row, index, annotations)
      { list: list, position: index + 1, user_id: row["user_id"], student_id: row["student_id"], name: row["name"],
        extra: row.except(*ROW_COLUMNS).compact.merge(annotations.fetch(row["user_id"], {})) }
    end

    def person_part(person, part)
      case part
      when "student_id" then person.student_id
      when "name" then person.anonymized ? ANONYMOUS : person.name
      else person.extra[part]
      end
    end

    def list_hash(row)
      row.extra.reject { |name, _| name.start_with?("_") }
         .merge({ "user_id" => row.user_id, "student_id" => row.student_id, "name" => row.anonymized ? ANONYMOUS : row.name }.compact)
    end
  end
end
