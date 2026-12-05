# 定義ファイル（package.yml）を読んだ中身から、配置データで使う項目名を組み立てる。
# 部品の中には、頭の名前（key）から項目名をいくつも出すものがある（開発者の決定・2026-12-05）。
#   person         … <key>_<part>（例：responsible_name）
#   daily_schedule … <key>_day<N>（その日の行の並び）と <key>_day<N>_date
#   money_table    … <key>_<費目>_amount / _detail / _funding、<key>_income_amount / _detail、<key>_total
#   computed       … 計算ごとに決まった後ろの名前（duration なら _hours / _minutes / _days）
# 書き間違いがあっても止まらず、組み立てられる分だけ組み立てる（間違いは Checker が知らせる）。
module FormPackages
  class Definition
    attr_reader :data

    def initialize(data)
      @data = data.is_a?(Hash) ? data : {}
    end

    def fields
      sections.flat_map { |section| section.is_a?(Hash) && section["fields"].is_a?(Array) ? section["fields"] : [] }
              .select { |field| field.is_a?(Hash) }
    end

    def sections
      data["sections"].is_a?(Array) ? data["sections"] : []
    end

    def auto
      data["auto"].is_a?(Hash) ? data["auto"] : {}
    end

    def computed
      data["computed"].is_a?(Hash) ? data["computed"] : {}
    end

    def templates
      data["templates"].is_a?(Array) ? data["templates"].select { |t| t.is_a?(Hash) } : []
    end

    # 入力欄・自動・計算の「頭の名前」の一覧
    def names
      fields.map { |f| f["key"] } + auto.keys + computed.keys
    end

    # 配置データで使える項目名 → 並びなら1行の中の項目名の一覧、1つの値なら nil
    def output_keys
      outputs = {}
      auto.each { |key, source| add_auto(outputs, key, source) }
      fields.each { |field| field_outputs(field).each { |name, columns| outputs[name] = columns } }
      computed.each do |key, spec|
        calc = Catalog::CALCS[spec["calc"]] if spec.is_a?(Hash)
        (calc ? calc[:outputs] : [ "" ]).each { |suffix| outputs["#{key}#{suffix}"] = nil }
      end
      outputs
    end

    # 入力欄1つが出す項目名 → 並びの列（1つの値なら nil）
    def field_outputs(field)
      key = field["key"].to_s
      case field["type"]
      when "person"
        Array(field["parts"]).to_h { |part| [ "#{key}_#{part}", nil ] }
      when "member_list", "roster"
        { key => Array(field["columns"]).map(&:to_s) }
      when "daily_schedule"
        schedule_outputs(key, field["max_days"])
      when "money_table"
        money_outputs(key, field)
      else
        { key => nil }
      end
    end

    # 入力の上限 → 項目名ごとに、文字なら字数、並びなら { 列 => 字数 }、金額なら { amount: 上限 }
    # 試し刷り用データが上限に収まっているかを確かめるのに使う
    def limits
      fields.each_with_object({}) { |field, limits| limits.merge!(field_limits(field)) }
    end

    private

    def field_limits(field)
      key = field["key"].to_s
      max_length = field["max_length"]
      case field["type"]
      when "text", "textarea", "advisor"
        max_length.is_a?(Integer) ? { key => max_length } : {}
      when "number"
        field["max"].is_a?(Numeric) ? { key => { amount: field["max"] } } : {}
      when "daily_schedule"
        return {} unless max_length.is_a?(Hash)

        schedule_outputs(key, field["max_days"]).each_key.with_object({}) do |name, limits|
          limits[name] = max_length.slice(*Catalog::SCHEDULE_COLUMNS) unless name.end_with?("_date")
        end
      when "money_table"
        money_limits(key, field, max_length.is_a?(Hash) ? max_length : {})
      else
        {}
      end
    end

    def money_limits(key, field, max_length)
      limits = {}
      money_outputs(key, field).each_key do |name|
        if name.end_with?("_amount") || name.end_with?("_total")
          limits[name] = { amount: field["max_amount"] } if field["max_amount"].is_a?(Numeric) && !name.end_with?("_total")
        elsif name == "#{key}_income_detail"
          limits[name] = max_length["income_detail"] if max_length["income_detail"].is_a?(Integer)
        elsif name.end_with?("_detail")
          limits[name] = max_length["detail"] if max_length["detail"].is_a?(Integer)
        end
      end
      limits
    end

    def add_auto(outputs, key, source)
      if Catalog::SOURCES[source] == :person
        Catalog::PERSON_PARTS.each { |part| outputs["#{key}_#{part}"] = nil }
      else
        outputs[key] = nil
      end
    end

    def schedule_outputs(key, max_days)
      days = max_days.is_a?(Integer) ? max_days : 0
      (1..days).each_with_object({}) do |n, outputs|
        outputs["#{key}_day#{n}"] = Catalog::SCHEDULE_COLUMNS
        outputs["#{key}_day#{n}_date"] = nil
      end
    end

    def money_outputs(key, field)
      items = field["items"].is_a?(Hash) ? field["items"].keys : []
      outputs = {}
      items.each do |item|
        outputs["#{key}_#{item}_amount"] = nil
        outputs["#{key}_#{item}_detail"] = nil
        outputs["#{key}_#{item}_funding"] = nil if field["funding"]
      end
      if field["income"]
        outputs["#{key}_income_amount"] = nil
        outputs["#{key}_income_detail"] = nil
      end
      outputs["#{key}_total"] = nil
      outputs
    end
  end
end
