require "json"
require "yaml"

module FormPdf
  # 書類の種類・版・記入内容から、その版の package.yml にしたがって様式を選び、1つの PDF にまとめる。
  #
  #   pdf = FormPdf::Builder.new(kind: "event_application", version: "v2", data: 記入内容).render
  #
  # - 記入内容は「配置データの項目名 → 値」の対応表（sample.json と同じ形）。値の出どころの解決や計算（人数・日数など）は呼び出し側がやる。
  # - 古い版の書類は、その版のフォルダの様式で出す（版は document_versions.template_set の "v1" など）。
  # - templates の when に合う様式だけを、書いた順に並べる。split があれば、並びを per_sheet 人ごとに分けて同じ様式を足す。
  # - 入らない値があれば、PDF を返さずに ContentError（problems つき）を起こす。保存・確定のときに API から使う前提。
  class Builder
    VERSION_FORMAT = /\Av([1-9][0-9]*)\z/

    def self.default_root = Rails.root.join("form_packages")

    # その種類の一番新しい版（"v2" など）
    def self.latest_version(kind, root: default_root)
      numbers = Dir.children(package_dir(root, kind)).filter_map { |name| name[VERSION_FORMAT, 1]&.to_i }
      raise PackageNotFound, "書類の種類「#{kind}」に版がない" if numbers.empty?

      "v#{numbers.max}"
    end

    def self.package_dir(root, kind)
      raise PackageNotFound, "書類の種類の名前の形が違う：#{kind.inspect}" unless kind.to_s.match?(FormPackages::Catalog::NAME_FORMAT)

      dir = File.join(root.to_s, kind.to_s)
      raise PackageNotFound, "書類の種類「#{kind}」がない" unless File.directory?(dir)

      dir
    end

    attr_reader :kind, :version

    def initialize(kind:, version:, data:, root: self.class.default_root, font_path: Rails.application.config.x.form_pdf_font)
      @kind = kind.to_s
      @version = version.to_s.match?(/\A[1-9][0-9]*\z/) ? "v#{version}" : version.to_s
      raise PackageNotFound, "版の名前の形が違う：#{version.inspect}" unless @version.match?(VERSION_FORMAT)

      @dir = File.join(self.class.package_dir(root, @kind), @version)
      raise PackageNotFound, "書類の種類「#{@kind}」に版「#{@version}」がない" unless File.file?(File.join(@dir, "package.yml"))

      @data = data.to_h.deep_stringify_keys
      @font_path = font_path
    end

    # 戻り値：PDF のバイト列
    def render
      problems = []
      placed = Hash.new { |hash, key| hash[key] = Set.new }
      reported = Set.new
      output = CombinePDF.new
      sheets(problems, reported).each do |sheet|
        result = overlay(sheet[:template]).render(sheet[:data], sheet: sheet[:number], row_offsets: sheet[:offsets])
        problems.concat(result.problems)
        result.placed_rows.each { |field, rows| placed[field].merge(rows) }
        output << CombinePDF.parse(result.pdf)
      end
      problems.concat(unplaced_rows(placed, reported))
      raise ContentError.new(problems) if problems.any?

      output.to_pdf
    end

    # 出す様式の名前（when に合うもの。書いた順）
    def template_names
      definition.templates.select { |template| Condition.match?(template["when"], @data) }.map { |template| template["file"] }
    end

    private

    def definition
      @definition ||= FormPackages::Definition.new(YAML.safe_load_file(File.join(@dir, "package.yml")))
    end

    # 紙1枚ずつの { template:, number:, data:, offsets: }
    def sheets(problems, reported)
      definition.templates.select { |template| Condition.match?(template["when"], @data) }.flat_map do |template|
        name = template["file"]
        split = template["split"]
        next [ { template: name, number: 1, data: @data, offsets: {} } ] unless split

        split_sheets(name, split["list"], split["per_sheet"], problems, reported)
      end
    end

    # 並びを per_sheet 人ごとに分ける。2枚目以降は、番号の欄（row_number）を書いてある版だけで作れる
    def split_sheets(name, list, per_sheet, problems, reported)
      rows = Array(@data[list])
      count = [ (rows.size.to_f / per_sheet).ceil, 1 ].max
      if count > 1 && !row_numbers?(name, list)
        reported << list
        problems << Problem.new(code: "no_row_numbers", field: list, row: per_sheet + 1, template: name, sheet: 2,
                                message: "この版（#{@version}）の様式は2枚目の番号を書けないので、#{per_sheet} 人までしか載せられない")
        count = 1
      end
      Array.new(count) do |i|
        { template: name, number: i + 1, data: @data.merge(list => rows[i * per_sheet, per_sheet] || []), offsets: { list => i * per_sheet } }
      end
    end

    def row_numbers?(name, list)
      Array(layout(name)[list]).any? { |placement| placement["type"] == "row_number" }
    end

    # 並びの行のうち、どの様式にも枠がなかった行（黙って消さずに問題にする）
    def unplaced_rows(placed, reported)
      placed.except(*reported).filter_map do |field, rows|
        missing = Array(@data[field]).each_index.select { |i| Condition.present?(@data[field][i]) && !rows.include?(i) }
        next if missing.empty?

        Problem.new(code: "too_many_rows", field:, row: missing.first + 1,
                    message: "様式の行が足りない（#{missing.first + 1} 行目から #{missing.size} 行が入らない。入るのは #{rows.size} 行まで）")
      end
    end

    def overlay(name)
      @overlays ||= {}
      @overlays[name] ||= Overlay.new(background: File.binread(template_path(name, "pdf")), layout: layout(name),
                                      font_path: @font_path, template: name)
    end

    def layout(name)
      @layouts ||= {}
      @layouts[name] ||= JSON.parse(File.read(template_path(name, "json")))
    end

    def template_path(name, ext) = File.join(@dir, "templates", "#{name}.#{ext}")
  end
end
