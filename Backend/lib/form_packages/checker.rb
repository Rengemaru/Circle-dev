require "json"
require "yaml"

# 書類のまとまり（form_packages/）の中身の検査。
# 落ちたまとまりが1つでもあれば、通るまで出さない（開発者の決定・2026-12-05）。
# 自動テスト、bin/rails form_packages:check、将来のサーバー起動時とインポートで、同じこの検査を使う。
#
# 見ること（「書類のまとまりの設計」§2-5）：
#   そろっているか … 定義ファイル・試し刷り用データ・様式の背景 PDF と配置データがある。余計なファイルがない。名前が半角
#   書き方       … 必要な項目がある。知らない言葉（部品・出どころ・動き・計算）がない。項目名が重ならない。id と version がフォルダと合う
#   食い違い     … 配置データが使う項目が、全部定義ファイルにある（入力欄がどの様式にも使われていなければ注意）
#   版           … 控えた指紋と同じ（すでにある版が書き換えられていない）
#   用紙・文字数・自動の値・試し刷り … PDF を作って確かめる（PdfCheck。ほかの検査に通った版だけ）
module FormPackages
  class Checker
    Problem = Data.define(:level, :where, :message) do
      def to_s
        "#{level == :error ? 'エラー' : '注意'}  #{where}: #{message}"
      end
    end

    Result = Data.define(:problems) do
      def errors = problems.select { |p| p.level == :error }
      def warnings = problems.select { |p| p.level == :warning }
      def ok? = errors.empty?
    end

    VERSION_DIR = /\Av([1-9][0-9]*)\z/

    def self.default_root
      Rails.root.join("form_packages")
    end

    # departments … 学部・学科の書類に書く短い名前（{ "faculty" => [...], "department" => [...] }）。
    #                省いたら config/departments.yml の中身。テストではわざと長い名前を渡す
    def initialize(root = self.class.default_root, font_path: Rails.application.config.x.form_pdf_font, departments: nil)
      @root = root.to_s
      @font_path = font_path
      @auto_values = departments ? AutoValues.new(departments:) : AutoValues.new
    end

    def run
      @problems = []
      check_root
      versions = load_versions
      @event_names = event_application_names(versions)
      versions.each do |version|
        before = @problems.count { |p| p.level == :error }
        check_version(version)
        check_pdf(version) if version[:data] && @problems.count { |p| p.level == :error } == before
      end
      check_fingerprints(versions)
      Result.new(problems: @problems)
    end

    private

    attr_reader :root

    # ---- 一番上 -------------------------------------------------------------

    def check_root
      return error(".", "まとまりのフォルダがありません: #{root}") unless File.directory?(root)

      entries(root).each do |name|
        path = File.join(root, name)
        if File.directory?(path)
          error(name, "種類の名前は半角の英小文字・数字・アンダーバーだけにする") unless name.match?(Catalog::NAME_FORMAT)
        elsif !Catalog::ROOT_FILES.include?(name)
          error(name, "ここに置けるのは種類のフォルダと #{Catalog::ROOT_FILES.join('、')} だけ")
        end
      end
    end

    # 種類ごとの版のフォルダを集め、定義ファイルを読む
    def load_versions
      return [] unless File.directory?(root)

      entries(root).select { |name| File.directory?(File.join(root, name)) }.flat_map do |kind|
        dirs = entries(File.join(root, kind))
        numbers = dirs.filter_map { |name| name[VERSION_DIR, 1]&.to_i }
        (dirs - numbers.map { |n| "v#{n}" }).each do |name|
          error("#{kind}/#{name}", "種類のフォルダの中に置けるのは版のフォルダ（v1、v2 …）だけ")
        end
        error(kind, "版のフォルダが1つもない") if numbers.empty?
        missing = (1..numbers.max.to_i).to_a - numbers
        error(kind, "版の番号が飛んでいる（ない版：#{missing.map { |n| "v#{n}" }.join('、')}）") if missing.any?

        numbers.sort.map { |n| load_version(kind, n) }
      end
    end

    def load_version(kind, number)
      where = "#{kind}/v#{number}"
      dir = File.join(root, kind, "v#{number}")
      path = File.join(dir, "package.yml")
      data = nil
      if File.file?(path)
        begin
          data = YAML.safe_load_file(path)
          error("#{where}/package.yml", "中身が項目の一覧（YAML の対応表）になっていない") unless data.is_a?(Hash)
        rescue Psych::Exception => e
          error("#{where}/package.yml", "YAML として読めない（#{e.message}）")
        end
      end
      { kind:, number:, where:, dir:, data: data.is_a?(Hash) ? data : nil, definition: Definition.new(data) }
    end

    # 行事の申請（event: new の種類）の一番新しい版の項目名。event.<項目名> の確かめに使う
    def event_application_names(versions)
      latest = versions.select { |v| v[:data]&.fetch("event", nil) == "new" }
                       .group_by { |v| v[:kind] }
                       .transform_values { |vs| vs.max_by { |v| v[:number] } }
                       .values
      error(".", "行事とのつながりが new の種類が2つ以上ある（#{latest.map { |v| v[:kind] }.join('、')}）") if latest.size > 1
      return nil if latest.empty?

      definition = latest.first[:definition]
      definition.names + definition.output_keys.keys
    end

    # ---- 版1つ --------------------------------------------------------------

    def check_version(version)
      @where = version[:where]
      check_files(version)
      data = version[:data]
      return unless data

      @definition = version[:definition]
      @outputs = @definition.output_keys
      @used = Set.new
      check_top(version, data)
      check_auto(data)
      check_sections(data)
      check_computed(data)
      check_actions(data)
      check_templates(version, data)
      check_sample(version)
      warn_unused_fields
    end

    # そろっているか
    def check_files(version)
      dir = version[:dir]
      entries(dir).each do |name|
        error("#{@where}/#{name}", "版のフォルダに置けるのは #{Catalog::VERSION_FILES.join('、')} だけ") unless Catalog::VERSION_FILES.include?(name)
      end
      error(@where, "定義ファイル package.yml がない") unless File.file?(File.join(dir, "package.yml"))
      error(@where, "試し刷り用の架空データ sample.json がない") unless File.file?(File.join(dir, "sample.json"))
      error(@where, "様式のフォルダ templates がない") unless File.directory?(File.join(dir, "templates"))
    end

    def check_top(version, data)
      (data.keys - Catalog::TOP_KEYS).each { |key| error(file, "知らない項目「#{key}」") }
      (Catalog::REQUIRED_TOP_KEYS - data.keys).each { |key| error(file, "「#{key}」が書いていない") }
      error(file, "id（#{data['id'].inspect}）がフォルダの名前（#{version[:kind]}）と合っていない") if data.key?("id") && data["id"] != version[:kind]
      if data.key?("version") && data["version"] != version[:number]
        error(file, "version（#{data['version'].inspect}）がフォルダの名前（v#{version[:number]}）と合っていない")
      end
      %w[name note description].each do |key|
        error(file, "「#{key}」は文字で書く") if data.key?(key) && !text?(data[key])
      end
      if data.key?("who_can_create") && !Catalog::WHO_CAN_CREATE.include?(data["who_can_create"])
        error(file, "who_can_create は #{Catalog::WHO_CAN_CREATE.join(' か ')}（書いてあるのは #{data['who_can_create'].inspect}）")
      end
      if data.key?("event") && !Catalog::EVENT_LINKS.include?(data["event"])
        error(file, "event は #{Catalog::EVENT_LINKS.join(' か ')}（書いてあるのは #{data['event'].inspect}）")
      end
      check_duplicate_names
    end

    def check_duplicate_names
      reported = @definition.names.tally.select { |_, count| count > 1 }
      reported.each { |name, count| error(file, "項目名「#{name}」が #{count} か所にある") }
      produced = @definition.auto.flat_map { |key, source| auto_outputs(key, source) } +
                 @definition.fields.flat_map { |field| @definition.field_outputs(field).keys } +
                 @definition.computed.flat_map { |key, spec| Definition.new("computed" => { key => spec }).output_keys.keys }
      produced.tally.each do |name, count|
        error(file, "組み立てた項目名「#{name}」が重なっている") if count > 1 && !reported.key?(name)
      end
    end

    def auto_outputs(key, source)
      Definition.new("auto" => { key => source }).output_keys.keys
    end

    def check_auto(data)
      return unless data.key?("auto")
      return error(file, "auto は「項目名: 出どころ」の対応表で書く") unless data["auto"].is_a?(Hash)

      data["auto"].each do |key, source|
        check_name(key, "auto の項目名")
        kind = source_kind(source, "auto の「#{key}」")
        error(file, "auto の「#{key}」に並び（#{source}）は書けない。並びは roster か member_list で書く") if kind == :list
      end
    end

    # ---- 入力欄 -------------------------------------------------------------

    def check_sections(data)
      return unless data.key?("sections")
      return error(file, "sections は並び（- で始まる行）で書く") unless data["sections"].is_a?(Array)

      data["sections"].each_with_index do |section, i|
        label = "sections の #{i + 1} 番目"
        next error(file, "#{label} が「title と fields」の形になっていない") unless section.is_a?(Hash)

        (section.keys - %w[title when fields]).each { |key| error(file, "#{label} に知らない項目「#{key}」") }
        error(file, "#{label} に title がない") unless text?(section["title"])
        check_condition(section["when"], "#{label} の when") if section.key?("when")
        next error(file, "#{label} の fields が並びになっていない") unless section["fields"].is_a?(Array)

        section["fields"].each { |field| check_field(field, label) }
      end
    end

    def check_field(field, section_label)
      return error(file, "#{section_label} に、key・label・type の形になっていない入力欄がある") unless field.is_a?(Hash)

      key = field["key"]
      label = "入力欄「#{key}」"
      check_name(key, "入力欄の key")
      error(file, "#{label} に label がない") unless text?(field["label"])
      part = Catalog::PARTS[field["type"]]
      return error(file, "#{label} の部品「#{field['type']}」は知らない名前（使えるのは #{Catalog::PARTS.keys.join('、')}）") unless part

      (field.keys - Catalog::COMMON_FIELD_KEYS - part[:extra]).each { |name| error(file, "#{label} に知らない項目「#{name}」（部品 #{field['type']}）") }
      part[:required].each { |name| error(file, "#{label} に「#{name}」がない（部品 #{field['type']}）") unless field.key?(name) }
      boolean(field, "required", label)
      check_default(field, part, label) if field.key?("default")
      send(:"check_#{field['type']}_field", field, label) if respond_to?(:"check_#{field['type']}_field", true)
    end

    def check_default(field, part, label)
      kind = source_kind(field["default"], "#{label} の default")
      return if kind.nil? || kind == :any || kind == part[:value]

      error(file, "#{label} の default（#{field['default']}）は部品 #{field['type']} に合わない形の値")
    end

    def check_text_field(field, label) = positive_integer(field, "max_length", label)
    def check_textarea_field(field, label) = positive_integer(field, "max_length", label)

    def check_number_field(field, label)
      %w[min max].each { |name| error(file, "#{label} の #{name} は数字で書く") if field.key?(name) && !field[name].is_a?(Numeric) }
    end

    def check_select_field(field, label) = check_options(field, label)
    def check_checkboxes_field(field, label) = check_options(field, label)

    def check_options(field, label)
      options = field["options"]
      return error(file, "#{label} の options は、選べる文字の並びで書く") unless options.is_a?(Array) && options.any? && options.all? { |o| text?(o) }

      options.tally.each { |option, count| error(file, "#{label} の options に「#{option}」が重なっている") if count > 1 }
    end

    def check_person_field(field, label)
      parts = field["parts"]
      return error(file, "#{label} の parts は並びで書く（使えるのは #{Catalog::PERSON_PARTS.join('、')}）") unless parts.is_a?(Array) && parts.any?

      (parts - Catalog::PERSON_PARTS).each { |part| error(file, "#{label} の parts に知らない名前「#{part}」（使えるのは #{Catalog::PERSON_PARTS.join('、')}）") }
    end

    def check_advisor_field(field, label)
      boolean(field, "allow_free_text", label)
      if field["allow_free_text"] == true
        field.key?("max_length") ? positive_integer(field, "max_length", label) : error(file, "#{label} は手入力ができるので max_length を書く")
      elsif field.key?("max_length")
        error(file, "#{label} の max_length は、allow_free_text: true のときだけ書く")
      end
    end

    def check_member_list_field(field, label)
      candidates = field["candidates"]
      if candidates.is_a?(Array) && candidates.any?
        candidates.each do |source|
          error(file, "#{label} の candidates には部員の並びを書く（#{source} は使えない）") unless Catalog::SOURCES[source] == :list
        end
      else
        error(file, "#{label} の candidates は、出どころの並びで書く")
      end
      check_columns(field, label)
    end

    def check_roster_field(field, label)
      error(file, "#{label} の source には並びの出どころを書く（#{field['source']} は使えない）") unless Catalog::SOURCES[field["source"]] == :list
      check_columns(field, label)
    end

    def check_columns(field, label)
      columns = field["columns"]
      return error(file, "#{label} の columns は並びで書く（使えるのは #{Catalog::LIST_COLUMNS.join('、')}）") unless columns.is_a?(Array) && columns.any?

      (columns - Catalog::LIST_COLUMNS).each { |column| error(file, "#{label} の columns に知らない名前「#{column}」") }
    end

    def check_daily_schedule_field(field, label)
      %w[from to].each { |name| reference(field[name], "#{label} の #{name}") }
      positive_integer(field, "max_days", label)
      rows = field["max_rows"]
      unless rows.is_a?(Array) && rows.all? { |n| n.is_a?(Integer) && n.positive? } && rows.size == field["max_days"]
        error(file, "#{label} の max_rows は、日ごとの行数を max_days と同じ数だけ並べる")
      end
      check_length_table(field["max_length"], Catalog::SCHEDULE_COLUMNS, Catalog::SCHEDULE_COLUMNS, "#{label} の max_length")
    end

    # { 名前: 字数 } の対応表。names だけ書けて、required は必ず書く
    def check_length_table(table, names, required, label)
      return error(file, "#{label} は「#{names.join('・')}: 字数」の対応表で書く") unless table.is_a?(Hash)

      (table.keys - names).each { |name| error(file, "#{label} に知らない項目「#{name}」（書けるのは #{names.join('、')}）") }
      required.each do |name|
        next error(file, "#{label} に「#{name}」がない") unless table.key?(name)

        error(file, "#{label} の #{name} は1以上の数字で書く") unless table[name].is_a?(Integer) && table[name].positive?
      end
    end

    def check_money_table_field(field, label)
      items = field["items"]
      if items.is_a?(Hash) && items.any?
        items.each do |item, title|
          check_name(item, "#{label} の費目の名前")
          error(file, "#{label} の費目「#{item}」に画面で出す名前がない") unless text?(title)
        end
      else
        error(file, "#{label} の items は「費目の名前: 画面で出す名前」の対応表で書く")
      end
      if field.key?("funding") && !(field["funding"].is_a?(Array) && field["funding"].any? && field["funding"].all? { |f| text?(f) })
        error(file, "#{label} の funding は、財源の名前の並びで書く")
      end
      boolean(field, "income", label)
      error(file, "#{label} の max_amount は1以上の数字で書く") if field.key?("max_amount") && !(field["max_amount"].is_a?(Integer) && field["max_amount"].positive?)
      texts = field["income"] == true ? Catalog::MONEY_TEXTS : %w[detail]
      check_length_table(field["max_length"], texts, texts, "#{label} の max_length") if field.key?("max_length")
    end

    # ---- 計算・動き ----------------------------------------------------------

    def check_computed(data)
      return unless data.key?("computed")
      return error(file, "computed は「項目名: 計算の書き方」の対応表で書く") unless data["computed"].is_a?(Hash)

      data["computed"].each do |key, spec|
        check_name(key, "computed の項目名")
        label = "computed の「#{key}」"
        next error(file, "#{label} は calc と使う項目で書く") unless spec.is_a?(Hash)

        calc = Catalog::CALCS[spec["calc"]]
        next error(file, "#{label} の計算「#{spec['calc']}」は知らない名前（使えるのは #{Catalog::CALCS.keys.join('、')}）") unless calc

        (spec.keys - [ "calc" ] - calc[:args]).each { |name| error(file, "#{label} に知らない項目「#{name}」") }
        calc[:args].each do |name|
          spec.key?(name) ? reference(spec[name], "#{label} の #{name}") : error(file, "#{label} に「#{name}」がない")
        end
      end
    end

    def check_actions(data)
      return unless data.key?("on_confirm")
      return error(file, "on_confirm は動きの名前の並びで書く") unless data["on_confirm"].is_a?(Array)

      data["on_confirm"].each do |action|
        error(file, "on_confirm の動き「#{action}」は知らない名前（使えるのは #{Catalog::ACTIONS.keys.join('、')}）") unless Catalog::ACTIONS.key?(action)
      end
    end

    # ---- 様式と配置データ -----------------------------------------------------

    def check_templates(version, data)
      return unless data.key?("templates")
      return error(file, "templates は並びで書く") unless data["templates"].is_a?(Array) && data["templates"].any?

      listed = []
      data["templates"].each_with_index do |template, i|
        label = "templates の #{i + 1} 番目"
        next error(file, "#{label} が「file と title」の形になっていない") unless template.is_a?(Hash)

        (template.keys - Catalog::TEMPLATE_KEYS).each { |key| error(file, "#{label} に知らない項目「#{key}」") }
        error(file, "#{label} に title がない") unless text?(template["title"])
        check_condition(template["when"], "#{label} の when") if template.key?("when")
        check_split(template["split"], "#{label} の split") if template.key?("split")
        name = template["file"]
        next error(file, "#{label} の file は、拡張子なしの半角の名前で書く") unless name.is_a?(String) && name.match?(Catalog::NAME_FORMAT)

        error(file, "様式「#{name}」が2回書いてある") if listed.include?(name)
        listed << name
        check_template_files(version, name)
      end
      check_extra_template_files(version, listed)
    end

    def check_template_files(version, name)
      pdf = File.join(version[:dir], "templates", "#{name}.pdf")
      json = File.join(version[:dir], "templates", "#{name}.json")
      if !File.file?(pdf)
        error("#{@where}/templates", "様式「#{name}」の背景 PDF（#{name}.pdf）がない")
      elsif File.binread(pdf, 5) != "%PDF-"
        error("#{@where}/templates/#{name}.pdf", "PDF のファイルになっていない")
      end
      return error("#{@where}/templates", "様式「#{name}」の配置データ（#{name}.json）がない") unless File.file?(json)

      check_layout(json, "#{@where}/templates/#{name}.json")
    end

    def check_extra_template_files(version, listed)
      dir = File.join(version[:dir], "templates")
      return unless File.directory?(dir)

      allowed = listed.flat_map { |name| [ "#{name}.pdf", "#{name}.json" ] }
      (entries(dir) - allowed).each do |name|
        error("#{@where}/templates/#{name}", "定義ファイルの templates に書いていないファイル（名前は半角の英小文字・数字・アンダーバー）")
      end
    end

    # 食い違い：配置データが使う項目が、全部定義ファイルにあるか
    def check_layout(path, where)
      layout = JSON.parse(File.read(path))
      return error(where, "中身が「項目名: 配置の並び」の対応表になっていない") unless layout.is_a?(Hash)

      layout.each do |key, placements|
        next if key.start_with?("_")

        @used << key
        next error(where, "項目「#{key}」が定義ファイルにない（入力欄・auto・computed のどれにもない）") unless @outputs.key?(key)
        next error(where, "項目「#{key}」の配置が並びになっていない") unless placements.is_a?(Array) && placements.all?(Hash)

        check_placement_columns(where, key, placements)
      end
    rescue JSON::ParserError => e
      error(where, "JSON として読めない（#{e.message.lines.first&.strip}）")
    end

    def check_placement_columns(where, key, placements)
      columns = @outputs[key]
      placements.filter_map { |p| p["key"] }.uniq.each do |column|
        if columns.nil?
          error(where, "項目「#{key}」は並びではないのに、配置に key（#{column}）がある")
        elsif !columns.include?(column)
          error(where, "項目「#{key}」の列「#{column}」が定義ファイルにない（あるのは #{columns.join('、')}）")
        end
      end
    end

    def check_split(split, label)
      return error(file, "#{label} は list と per_sheet で書く") unless split.is_a?(Hash)

      (split.keys - Catalog::SPLIT_KEYS).each { |key| error(file, "#{label} に知らない項目「#{key}」") }
      if @outputs[split["list"]].nil?
        error(file, "#{label} の list（#{split['list'].inspect}）が、定義ファイルにある並びの項目になっていない")
      else
        @used << split["list"]
      end
      error(file, "#{label} の per_sheet は1以上の数字で書く") unless split["per_sheet"].is_a?(Integer) && split["per_sheet"].positive?
    end

    # ---- 条件 ---------------------------------------------------------------

    def check_condition(condition, label)
      return error(file, "#{label} は { field: 項目名, equals: 値 } の形で書く") unless condition.is_a?(Hash) && condition.any?

      groups = condition.keys & Catalog::CONDITION_GROUPS
      return check_condition_group(condition, groups, label) if groups.any?

      (condition.keys - [ "field" ] - Catalog::CONDITION_OPERATORS).each { |key| error(file, "#{label} に知らない言葉「#{key}」（使えるのは field、#{Catalog::CONDITION_OPERATORS.join('、')}、#{Catalog::CONDITION_GROUPS.join('、')}）") }
      condition.key?("field") ? reference(condition["field"], "#{label} の field") : error(file, "#{label} に field がない")
      operators = condition.keys & Catalog::CONDITION_OPERATORS
      return error(file, "#{label} には #{Catalog::CONDITION_OPERATORS.join('・')} のどれか1つを書く") unless operators.size == 1

      error(file, "#{label} の present は true と書く") if operators == [ "present" ] && condition["present"] != true
      error(file, "#{label} の more_than は数字で書く") if operators == [ "more_than" ] && !condition["more_than"].is_a?(Integer)
    end

    def check_condition_group(condition, groups, label)
      return error(file, "#{label} の all・any は、それだけを1つ書く") unless condition.size == 1

      list = condition[groups.first]
      return error(file, "#{label} の #{groups.first} は条件の並びで書く") unless list.is_a?(Array) && list.any?

      list.each_with_index { |sub, i| check_condition(sub, "#{label} の #{groups.first} の #{i + 1} 番目") }
    end

    # ---- 試し刷り用データ -----------------------------------------------------

    # 試し刷り用データが、入力画面で止める上限に収まっているか
    def check_sample_limits(sample, limits)
      limits.each do |key, limit|
        (sample[key].is_a?(Array) ? sample[key] : [ sample[key] ]).each do |value|
          if limit.is_a?(Integer)
            over_length(key, value, limit)
          elsif limit.key?(:amount)
            error("#{@where}/sample.json", "項目「#{key}」の金額（#{value}）が上限（#{limit[:amount]}）を超えている") if value.is_a?(Numeric) && value > limit[:amount]
          elsif value.is_a?(Hash)
            limit.each { |column, length| over_length("#{key} の #{column}", value[column], length) }
          end
        end
      end
    end

    def over_length(label, value, limit)
      return unless value.is_a?(String) && value.length > limit

      error("#{@where}/sample.json", "項目「#{label}」が #{value.length} 字で、上限（#{limit} 字）を超えている")
    end

    def check_sample(version)
      path = File.join(version[:dir], "sample.json")
      return unless File.file?(path)

      sample = JSON.parse(File.read(path))
      return error("#{@where}/sample.json", "中身が「項目名: 値」の対応表になっていない") unless sample.is_a?(Hash)

      sample.each_key do |key|
        error("#{@where}/sample.json", "項目「#{key}」が定義ファイルにない") unless key.start_with?("_") || @outputs.key?(key)
      end
      check_sample_limits(sample, @definition.limits)
      (@used.to_a & (@outputs.keys - sample.keys)).sort.each do |key|
        warning("#{@where}/sample.json", "様式で使う項目「#{key}」の値がない（試し刷りで空欄になる）")
      end
    rescue JSON::ParserError => e
      error("#{@where}/sample.json", "JSON として読めない（#{e.message.lines.first&.strip}）")
    end

    # 入力欄が、どの様式にも条件にも使われていなければ注意を出す
    def warn_unused_fields
      @definition.fields.each do |field|
        next unless field["key"].is_a?(String)

        outputs = @definition.field_outputs(field).keys
        warning(file, "入力欄「#{field['key']}」が、どの様式にも条件にも使われていない") if (outputs & @used.to_a).empty?
      end
    end

    # ---- 用紙・文字数・試し刷り ---------------------------------------------------

    def check_pdf(version)
      PdfCheck.new(version, root:, font_path: @font_path, auto_values: @auto_values).run.errors.each { |where, message| error(where, message) }
    end

    # ---- 版の指紋 -----------------------------------------------------------

    def check_fingerprints(versions)
      path = File.join(root, "fingerprints.yml")
      recorded = Fingerprint.load(path)
      present = versions.map { |v| v[:where] }
      versions.each do |version|
        expected = recorded[version[:where]]
        if expected.nil?
          error(version[:where], "指紋が控えていない。新しい版なら bin/rails form_packages:fingerprint で控える")
        elsif expected != Fingerprint.of(version[:dir])
          error(version[:where], "控えた指紋と中身が違う。すでにある版は書き換えない。直したいときは新しい版のフォルダを足し、この版は元に戻す")
        end
      end
      (recorded.keys - present).each { |name| error("fingerprints.yml", "版「#{name}」のフォルダがない。古い版は消さない") }
    end

    # ---- 道具 ---------------------------------------------------------------

    # 出どころの名前を確かめて、値の形（:scalar / :person / :list / :any）を返す
    def source_kind(source, label)
      return Catalog::SOURCES[source] if Catalog::SOURCES.key?(source)

      prefix, key = source.to_s.split(".", 2)
      unless Catalog::SOURCE_PREFIXES.include?(prefix) && key.to_s.match?(Catalog::NAME_FORMAT)
        error(file, "#{label} の出どころ「#{source}」は知らない名前（使えるのは #{Catalog::SOURCES.keys.join('、')}、event.<項目名>、previous.<項目名>）")
        return nil
      end
      prefix == "event" ? check_event_source(key, label) : check_previous_source(key, label)
      :any
    end

    def check_event_source(key, label)
      return error(file, "#{label} の event.#{key} は、行事とのつながりが confirmed の種類だけで使える") unless @definition.data["event"] == "confirmed"
      return error(file, "#{label} の event.#{key} を使うには、行事とのつながりが new の種類が要る") if @event_names.nil?

      error(file, "#{label} の event.#{key} が、行事の申請の定義ファイルにない") unless @event_names.include?(key)
    end

    def check_previous_source(key, label)
      error(file, "#{label} の previous.#{key} が、この定義ファイルにない") unless (@definition.names + @outputs.keys).include?(key)
    end

    # 条件や計算で使う項目名が、定義ファイルにあるか
    def reference(key, label)
      if key.is_a?(String) && (@outputs.key?(key) || @definition.names.include?(key))
        @used << key
      else
        error(file, "#{label}（#{key.inspect}）が定義ファイルにない項目")
      end
    end

    def check_name(name, label)
      error(file, "#{label}「#{name}」は半角の英小文字・数字・アンダーバーだけにする") unless name.is_a?(String) && name.match?(Catalog::NAME_FORMAT)
    end

    def positive_integer(field, name, label)
      error(file, "#{label} の #{name} は1以上の数字で書く") if field.key?(name) && !(field[name].is_a?(Integer) && field[name].positive?)
    end

    def boolean(field, name, label)
      error(file, "#{label} の #{name} は true か false で書く") if field.key?(name) && ![ true, false ].include?(field[name])
    end

    def text?(value) = value.is_a?(String) && !value.strip.empty?

    def file = "#{@where}/package.yml"

    def entries(dir)
      Dir.children(dir).reject { |name| Fingerprint::IGNORED_FILES.include?(name) }.sort
    end

    def error(where, message) = @problems << Problem.new(level: :error, where:, message:)
    def warning(where, message) = @problems << Problem.new(level: :warning, where:, message:)
  end
end
