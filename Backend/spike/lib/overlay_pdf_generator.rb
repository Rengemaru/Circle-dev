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
#   "mask": true を付けると、値が空でもその枠を白で塗る（背景に数式の結果の 0 などが印字されている欄用）。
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
    @layout = layout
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
      @layout.each do |field, placements|
        value = data[field]
        Array(placements).each do |placement|
          next unless placement.fetch("page", 1) == page_no

          # 背景に数式の結果（0 や ¥0）が印字されている欄は、値が空でも白で塗りつぶす
          draw_mask(pdf, placement, origin) if placement["mask"]
          next if value.nil? || value.to_s.empty?

          spec = placement.merge(overflow_overrides.key?(field) ? { "overflow" => overflow_overrides[field] } : {})
          draw_text(pdf, field, value.to_s, spec, page_no, origin)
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

  private

  PageInfo = Struct.new(:width, :height, :origin_x, :origin_y, :rotate)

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
      yield pdf, i + 1, [info.origin_x, info.origin_y]
    end
    pdf.render
  end

  # MediaBox の原点が (0,0) でない PDF に備えて、原点の分だけページを大きく取る。
  def page_size_for(info)
    [info.width + info.origin_x, info.height + info.origin_y]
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
      at: [spec.fetch("x").to_f + origin[0], spec.fetch("y").to_f + origin[1]],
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
      pdf.fill_rectangle([spec.fetch("x").to_f + origin[0], spec.fetch("y").to_f + origin[1]], spec.fetch("width").to_f, h)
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
        pdf.stroke_line([ox + x, oy], [ox + x, oy + h])
        next unless major

        pdf.fill_color("3366FF")
        pdf.draw_text(x.to_i.to_s, at: [ox + x + 1, oy + 2], size: 5)
        pdf.draw_text(x.to_i.to_s, at: [ox + x + 1, oy + h - 7], size: 5)
      end
      (0..h).step(step) do |y|
        major = (y % 50).zero?
        pdf.stroke_color(major ? "3366FF" : "99BBFF")
        pdf.line_width(major ? 0.4 : 0.1)
        pdf.stroke_line([ox, oy + y], [ox + w, oy + y])
        next unless major

        pdf.fill_color("3366FF")
        pdf.draw_text(y.to_i.to_s, at: [ox + 2, oy + y + 1], size: 5)
        pdf.draw_text(y.to_i.to_s, at: [ox + w - 14, oy + y + 1], size: 5)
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
      @layout.each do |field, placements|
        Array(placements).each do |p|
          next unless p.fetch("page", 1) == page_no

          x = p.fetch("x").to_f + origin[0]
          y = p.fetch("y").to_f + origin[1]
          h = (p["height"] || p.fetch("size", DEFAULT_SIZE).to_f * LINE_HEIGHT_RATIO).to_f
          pdf.stroke_rectangle([x, y], p.fetch("width").to_f, h)
          pdf.draw_text(field, at: [x, y + 1.5], size: 5)
        end
      end
    end
    pdf.fill_color("000000")
    pdf.stroke_color("000000")
  end
end
