# frozen_string_literal: true

require "prawn"
require "combine_pdf"

# 背景 PDF（大学の様式）の上に、文字だけのページを重ねて 1 つの PDF にする。
#
# 後で Rails の PdfGenerator サービスに移す前提で、入出力は素朴な Ruby の値に限っている
# （Hash / String / バイト列）。ファイルの読み書きは呼び出し側（generate.rb）が行う。
#
# 座標系：Prawn と同じく原点は「ページの左下」、単位は pt（1pt = 1/72 inch）。
# 配置の x, y は「テキスト枠の左上の角」を指す。
#
# 配置（layout）の形式：
#   {
#     "event_name" => [
#       { "page" => 1, "x" => 120, "y" => 540, "width" => 200, "height" => 14,
#         "size" => 10.5, "overflow" => "shrink", "align" => "left", "valign" => "center" }
#     ]
#   }
#   1 項目に複数の配置を書ける（同じ値を別の欄・別のページにも出すため）。
#   "_" で始まるキーは説明用のメモとして無視する。
#   名簿のような配列データは "index"（n 番目）と "key"（その中の項目）で取り出し、
#   同じ間隔で並ぶ行は "repeat" で 1 行分の配置から展開する（expand_repeats を参照）。
#   "mask": true を付けると、値が空でもその枠を白で塗る（背景に数式の結果の 0 などが印字されている欄用）。
#
# 配置の種類（type。省略時は text）：
#   text   … 値を文字として書く。"format" で値を欄の形に変換できる（FORMATS を参照）。
#            "prefix" / "suffix" で前後に文字を足せる（例：日付の範囲の「～」）。
#   strike … 値が "when" と等しいとき、"lines"（[[x1, y1, x2, y2], ...]）に線を引く。
#            例：「行事・集会」の不要な方を抹消する。
#   check  … 値が "when" と等しい（値が配列なら "when" を含む）とき、(x, y) を中心に ✓ を描く。
#            "size" は ✓ の大きさ（pt）。
#   circle … 値が "when" と等しい（配列なら含む）とき、(x, y) を中心に横 rx・縦 ry の楕円で囲む。
#            「どちらかに〇をつける」欄用。
#   erase  … 値が空のとき、枠（x, y, width, height）を白で塗って、様式の印字を消す。値があるときは何もしない。
#            例：役員名簿で、その役職の人がいない行の印字済みの役名（「副部長」など）を消す。
#            罫線を消さないよう、枠は罫線の内側に取ること。
#
# overflow（文字が枠に入りきらないときの扱い）：
#   wrap     … 枠の幅で折り返す。height があれば、はみ出た分は切り捨てて警告する。
#              height がなければ下に伸びる（様式の罫線を越える可能性がある）。
#   shrink   … 枠（width × height）に収まるまで文字を小さくする。min_size（既定 6pt）
#              でも収まらなければ、はみ出た分を切り捨てて警告する。
#   truncate … 文字の大きさは変えず、枠に入らない分を切り捨てて警告する。
class OverlayPdfGenerator
  OVERFLOW_MODES = %w[wrap shrink truncate].freeze
  DEFAULT_SIZE = 10.5
  DEFAULT_MIN_SIZE = 6
  LINE_HEIGHT_RATIO = 1.25

  Warning = Struct.new(:field, :page, :message) do
    def to_s = "[#{field} / p#{page}] #{message}"
  end

  attr_reader :warnings

  # background: 背景 PDF のバイト列
  # layout:     上記形式の Hash
  # font_path:  埋め込む TrueType フォント（.ttf）のパス
  def initialize(background:, layout:, font_path:)
    @background = background
    @layout = expand_repeats(layout)
    @font_path = font_path
    @warnings = []
  end

  # data: { "event_name" => "…", ... }
  # overflow_overrides: { "purpose" => "truncate" } のように、配置の overflow を一時的に上書きする
  # 戻り値：合成した PDF のバイト列
  def generate(data, overflow_overrides: {})
    @warnings = []
    pages = background_pages
    overlay = build_overlay(pages) do |pdf, page_no, origin|
      each_placement(page_no) do |field, placement|
        value = pick_value(data[field], placement)
        # 背景に数式の結果（0 や ¥0）が印字されている欄は、値が空でも白で塗りつぶす
        draw_mask(pdf, placement, origin) if placement["mask"]
        if placement["type"] == "erase"
          draw_mask(pdf, placement, origin) if value.nil? || value.to_s.empty?
          next
        end
        next if value.nil? || value.to_s.empty?

        case placement.fetch("type", "text")
        when "strike"
          draw_strike(pdf, placement, origin) if value.to_s == placement.fetch("when").to_s
        when "check"
          draw_check(pdf, placement, origin) if Array(value).map(&:to_s).include?(placement.fetch("when").to_s)
        when "circle"
          draw_circle(pdf, placement, origin) if Array(value).map(&:to_s).include?(placement.fetch("when").to_s)
        else
          text = format_value(value, placement["format"], field, page_no)
          next if text.nil? || text.empty?

          text = "#{placement['prefix']}#{text}#{placement['suffix']}"

          spec = placement.merge(overflow_overrides.key?(field) ? { "overflow" => overflow_overrides[field] } : {})
          draw_text(pdf, field, text, spec, page_no, origin)
        end
      end
    end
    merge(overlay)
  end

  # 背景に 10pt 刻みのグリッドと座標ラベルを重ねた PDF（座標を調べる用）。
  # show_boxes: true なら、layout の各テキスト枠を赤枠で表示する。
  def grid(step: 10, show_boxes: true)
    @warnings = []
    pages = background_pages
    overlay = build_overlay(pages) do |pdf, page_no, origin|
      draw_grid(pdf, pages[page_no - 1], step, origin)
      draw_boxes(pdf, page_no, origin) if show_boxes
    end
    merge(overlay)
  end

  WEEKDAYS = %w[日 月 火 水 木 金 土].freeze

  # 値を欄の形に変換する。日付・日時は ISO 8601 の文字列（"2027-05-10" / "2027-05-10T13:30"）で受け取る。
  FORMATS = {
    "wareki_year" => ->(v) { (parse_time(v).year - 2018).to_s }, # 令和の年（2019 = 令和1）
    "wareki_date" => ->(v) { t = parse_time(v); "令和#{t.year - 2018}年#{t.month}月#{t.day}日" },
    "wareki_date_wday" => ->(v) { t = parse_time(v); "令和#{t.year - 2018}年#{t.month}月#{t.day}日（#{WEEKDAYS[t.wday]}）" },
    "month" => ->(v) { parse_time(v).month.to_s },
    "day" => ->(v) { parse_time(v).day.to_s },
    "wday" => ->(v) { WEEKDAYS[parse_time(v).wday] },
    "hour" => ->(v) { parse_time(v).hour.to_s },
    "minute" => ->(v) { format("%02d", parse_time(v).min) },
    "phone1" => ->(v) { v.to_s.split("-")[0].to_s },
    "phone2" => ->(v) { v.to_s.split("-")[1].to_s },
    "phone3" => ->(v) { v.to_s.split("-")[2].to_s },
    "yen" => ->(v) { "#{Integer(v).to_s.reverse.scan(/\d{1,3}/).join(",").reverse}円" },
    "number" => ->(v) { Integer(v).to_s.reverse.scan(/\d{1,3}/).join(",").reverse }, # 3 桁区切りだけ（「円」は様式に印字済みの欄用）
    "people" => ->(v) { "#{Integer(v)}名" }
  }.freeze

  def self.parse_time(value)
    require "time"
    Time.iso8601(value.to_s.length == 10 ? "#{value}T00:00:00+09:00" : value.to_s.sub(/(T\d\d:\d\d)\z/, '\1:00+09:00'))
  end

  private

  PageInfo = Struct.new(:width, :height, :origin_x, :origin_y, :rotate)

  # 配列データの取り出し："index" で n 番目（0 始まり）、"key" でその中の項目。
  #   例：participants = [{ "student_id" => "…", "name" => "…" }, ...]
  #       { "index": 0, "key": "name" } → participants[0]["name"]
  def pick_value(value, placement)
    if placement.key?("index")
      value = value.is_a?(Array) ? value[placement["index"]] : nil
    end
    if placement.key?("key")
      value = value.is_a?(Hash) ? value[placement["key"]] : nil
    end
    value
  end

  # "repeat": { "count": N, "dx": 0, "dy": -18, "start_index": 0 } を持つ配置を N 個に展開する。
  # i 番目は x + dx*i, y + dy*i に置き、"index" は start_index + i になる。
  # 列が 2 つある名簿は、列ごとに 1 つずつ repeat を書く（右列は start_index をずらす）。
  def expand_repeats(layout)
    layout.to_h do |field, placements|
      next [ field, placements ] if field.start_with?("_")

      expanded = Array(placements).flat_map do |pl|
        rep = pl["repeat"]
        next [ pl ] unless rep

        base = pl.reject { |k, _| k == "repeat" }
        Array.new(rep.fetch("count")) do |i|
          base.merge(
            "x" => (base.fetch("x") + rep.fetch("dx", 0) * i).round(2),
            "y" => (base.fetch("y") + rep.fetch("dy", 0) * i).round(2),
            "index" => rep.fetch("start_index", 0) + i
          )
        end
      end
      [ field, expanded ]
    end
  end

  def each_placement(page_no)
    @layout.each do |field, placements|
      next if field.start_with?("_")

      Array(placements).each do |placement|
        yield field, placement if placement.fetch("page", 1) == page_no
      end
    end
  end

  def format_value(value, format_name, field, page_no)
    return value.to_s if format_name.nil?

    formatter = FORMATS[format_name]
    unless formatter
      @warnings << Warning.new(field, page_no, "format=#{format_name.inspect} は未対応。そのまま書いた")
      return value.to_s
    end
    formatter.call(value)
  rescue ArgumentError, TypeError => e
    @warnings << Warning.new(field, page_no, "format=#{format_name} に変換できない値（#{value.inspect}）：#{e.message}")
    nil
  end

  # 書類の訂正の慣習に合わせ、既定は二重線（"gap" は 2 本の間隔 pt。"double": false で 1 本線）。
  def draw_strike(pdf, spec, origin)
    gap = spec.fetch("gap", 2.4).to_f
    offsets = spec.fetch("double", true) ? [ -gap / 2, gap / 2 ] : [ 0 ]
    pdf.save_graphics_state do
      pdf.line_width(spec.fetch("line_width", 0.6).to_f)
      spec.fetch("lines").each do |x1, y1, x2, y2|
        offsets.each do |d|
          pdf.stroke_line([ x1 + origin[0], y1 + origin[1] + d ], [ x2 + origin[0], y2 + origin[1] + d ])
        end
      end
    end
  end

  # 「どちらかに〇をつける」欄用。(x, y) を中心に、横 rx・縦 ry の楕円を描く。
  def draw_circle(pdf, spec, origin)
    pdf.save_graphics_state do
      pdf.line_width(spec.fetch("line_width", 0.8).to_f)
      pdf.stroke_ellipse([ spec.fetch("x").to_f + origin[0], spec.fetch("y").to_f + origin[1] ],
                         spec.fetch("rx").to_f, spec.fetch("ry").to_f)
    end
  end

  # フォントに ✓ の字形がなくても描けるよう、線で描く。
  def draw_check(pdf, spec, origin)
    s = spec.fetch("size", 8).to_f
    cx = spec.fetch("x").to_f + origin[0]
    cy = spec.fetch("y").to_f + origin[1]
    pdf.save_graphics_state do
      pdf.line_width(s * 0.12)
      pdf.cap_style(:round)
      pdf.join_style(:round)
      pdf.stroke do
        pdf.move_to(cx - s * 0.45, cy + s * 0.05)
        pdf.line_to(cx - s * 0.1, cy - s * 0.35)
        pdf.line_to(cx + s * 0.5, cy + s * 0.45)
      end
    end
  end

  def background_pages
    @background_pages ||= CombinePDF.parse(@background).pages.map do |page|
      x0, y0, x1, y1 = page.mediabox.map(&:to_f)
      rotate = page[:Rotate].to_i
      PageInfo.new(x1 - x0, y1 - y0, x0, y0, rotate)
    end
  end

  # 背景と同じページ数・同じ大きさの「文字だけの PDF」を Prawn で作る。
  def build_overlay(pages)
    first = pages.first
    pdf = Prawn::Document.new(page_size: page_size_for(first), margin: 0, skip_page_creation: true,
                              info: { Producer: "circle-docs overlay spike" })
    pdf.font_families.update("Body" => { normal: @font_path })

    pages.each_with_index do |info, i|
      if info.rotate != 0
        @warnings << Warning.new("-", i + 1, "背景ページに /Rotate #{info.rotate} が付いている。座標がずれるので書き出し方を見直すこと")
      end
      pdf.start_new_page(size: page_size_for(info), margin: 0)
      pdf.font("Body")
      yield pdf, i + 1, [ info.origin_x, info.origin_y ]
    end
    pdf.render
  end

  # MediaBox の原点が (0,0) でない PDF に備えて、原点の分だけページを大きく取る。
  def page_size_for(info)
    [ info.width + info.origin_x, info.height + info.origin_y ]
  end

  def merge(overlay_bytes)
    base = CombinePDF.parse(@background)
    over = CombinePDF.parse(overlay_bytes)
    base.pages.each_with_index { |page, i| page << over.pages[i] }
    base.to_pdf
  end

  def draw_text(pdf, field, text, spec, page_no, origin)
    mode = spec.fetch("overflow", "wrap")
    unless OVERFLOW_MODES.include?(mode)
      @warnings << Warning.new(field, page_no, "overflow=#{mode.inspect} は未対応。wrap として扱った")
      mode = "wrap"
    end

    size = spec.fetch("size", DEFAULT_SIZE).to_f
    width = spec.fetch("width").to_f
    height = spec["height"]&.to_f
    # shrink / truncate は高さが必須。省略時は 1 行分とみなす。
    height ||= size * LINE_HEIGHT_RATIO if mode != "wrap"

    options = {
      at: [ spec.fetch("x").to_f + origin[0], spec.fetch("y").to_f + origin[1] ],
      width: width,
      size: size,
      align: spec.fetch("align", "left").to_sym,
      valign: spec.fetch("valign", "top").to_sym,
      leading: spec.fetch("leading", 0).to_f,
      overflow: overflow_option(mode, height),
      document: pdf
    }
    options[:height] = height if height
    options[:min_font_size] = spec.fetch("min_size", DEFAULT_MIN_SIZE).to_f if mode == "shrink"

    box = Prawn::Text::Box.new(text, options)
    rest = box.render

    # Prawn は縮小後の文字サイズを公開していないため、内部の @font_size を読む（Prawn 2.5 で確認）
    used_size = box.instance_variable_get(:@font_size).to_f
    if mode == "shrink" && used_size < size
      @warnings << Warning.new(field, page_no, format("縮小して収めた（%.1fpt → %.1fpt）", size, used_size))
    end
    return if rest.to_s.empty?

    @warnings << Warning.new(field, page_no, "枠に入りきらず #{rest.length} 文字を切り捨てた：「#{rest[0, 20]}…」")
  end

  # テキスト枠と同じ範囲を白で塗る。罫線を消さないよう、枠は罫線の内側に取ること。
  def draw_mask(pdf, spec, origin)
    size = spec.fetch("size", DEFAULT_SIZE).to_f
    h = (spec["height"] || size * LINE_HEIGHT_RATIO).to_f
    pdf.save_graphics_state do
      pdf.fill_color("FFFFFF")
      pdf.fill_rectangle([ spec.fetch("x").to_f + origin[0], spec.fetch("y").to_f + origin[1] ], spec.fetch("width").to_f, h)
    end
    pdf.fill_color("000000")
  end

  def overflow_option(mode, height)
    case mode
    when "shrink" then :shrink_to_fit
    when "truncate" then :truncate
    else height ? :truncate : :expand
    end
  end

  def draw_grid(pdf, info, step, origin)
    ox, oy = origin
    w = info.width
    h = info.height
    pdf.save_graphics_state do
      (0..w).step(step) do |x|
        major = (x % 50).zero?
        pdf.stroke_color(major ? "3366FF" : "99BBFF")
        pdf.line_width(major ? 0.4 : 0.1)
        pdf.stroke_line([ ox + x, oy ], [ ox + x, oy + h ])
        next unless major

        pdf.fill_color("3366FF")
        pdf.draw_text(x.to_i.to_s, at: [ ox + x + 1, oy + 2 ], size: 5)
        pdf.draw_text(x.to_i.to_s, at: [ ox + x + 1, oy + h - 7 ], size: 5)
      end
      (0..h).step(step) do |y|
        major = (y % 50).zero?
        pdf.stroke_color(major ? "3366FF" : "99BBFF")
        pdf.line_width(major ? 0.4 : 0.1)
        pdf.stroke_line([ ox, oy + y ], [ ox + w, oy + y ])
        next unless major

        pdf.fill_color("3366FF")
        pdf.draw_text(y.to_i.to_s, at: [ ox + 2, oy + y + 1 ], size: 5)
        pdf.draw_text(y.to_i.to_s, at: [ ox + w - 14, oy + y + 1 ], size: 5)
      end
    end
    pdf.fill_color("000000")
    pdf.stroke_color("000000")
  end

  def draw_boxes(pdf, page_no, origin)
    pdf.save_graphics_state do
      pdf.stroke_color("FF0000")
      pdf.fill_color("FF0000")
      pdf.line_width(0.5)
      each_placement(page_no) do |field, p|
        case p.fetch("type", "text")
        when "strike"
          p.fetch("lines").each do |x1, y1, x2, y2|
            pdf.stroke_line([ x1 + origin[0], y1 + origin[1] ], [ x2 + origin[0], y2 + origin[1] ])
          end
          x1, y1 = p.fetch("lines").first
          pdf.draw_text("#{field}=#{p['when']}", at: [ x1 + origin[0], y1 + origin[1] + 2 ], size: 4)
        when "check"
          s = p.fetch("size", 8).to_f
          pdf.stroke_rectangle([ p.fetch("x").to_f + origin[0] - s / 2, p.fetch("y").to_f + origin[1] + s / 2 ], s, s)
          pdf.draw_text("#{field}=#{p['when']}", at: [ p.fetch("x").to_f + origin[0] + s / 2 + 1, p.fetch("y").to_f + origin[1] ], size: 4)
        else
          x = p.fetch("x").to_f + origin[0]
          y = p.fetch("y").to_f + origin[1]
          h = (p["height"] || p.fetch("size", DEFAULT_SIZE).to_f * LINE_HEIGHT_RATIO).to_f
          pdf.stroke_rectangle([ x, y ], p.fetch("width").to_f, h)
          label = p["format"] ? "#{field}:#{p['format']}" : field
          pdf.draw_text(label, at: [ x, y + 1.5 ], size: 4)
        end
      end
    end
    pdf.fill_color("000000")
    pdf.stroke_color("000000")
  end
end
