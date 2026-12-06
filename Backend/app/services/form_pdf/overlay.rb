require "prawn"
require "combine_pdf"

module FormPdf
  # 様式1枚（背景 PDF と配置データ）に、記入内容の文字や線を重ねる。TASK_00 の検証用の生成器を TASK_10 で本体に移したもの（元のコードは git の履歴にある）。
  #
  # 座標：Prawn と同じく原点は「ページの左下」、単位は pt。配置の x, y は枠の左上の角。
  # 配置データの書き方は Notion「再開と出力形式の決定」§8。
  #   1 項目に配置をいくつも書ける。"_" で始まるキーはメモとして読まない。
  #   index / key … 並びの n 番目（0 始まり）と、その中の項目。repeat … 1 行分の配置を N 行に展開する
  #   mask: true  … 値が空でも枠を白で塗る（背景に数式の結果の 0 などが印字されている欄）
  #
  # type（省略時は text）：
  #   text       … 値を文字で書く。format で欄の形に変える（Formats）。prefix / suffix で前後に文字を足す
  #   strike     … 値が when と等しいとき、lines に線を引く（既定は二重線）
  #   check      … 値が when と等しい（配列なら含む）とき、(x, y) を中心に ✓ を描く
  #   circle     … 値が when と等しい（配列なら含む）とき、(x, y) を中心に楕円で囲む
  #   erase      … 値が空のとき、枠を白で塗って様式の印字を消す（役員名簿の、人がいない行の役名など）
  #   row_number … 並びの番号の欄（v3 で追加）。2枚目以降だけ、印字ずみの番号を白で隠して 61〜 などと書く
  #
  # 文字が枠に入らないとき（TASK_05 の開発者の決定）：決められた大きさ（size）で入らなければ、紙の上で 8pt まで縮める。
  # 8pt でも入らなければ、切らずに問題（Problem）を返す。overflow（wrap / shrink / truncate）はどれもこの扱いになる。
  class Overlay
    MIN_SIZE = 8.0
    DEFAULT_SIZE = 10.5
    LINE_HEIGHT_RATIO = 1.25
    TYPES = %w[text strike check circle erase row_number].freeze
    OVERFLOW_MODES = %w[wrap shrink truncate].freeze

    # pdf … 重ねたあとの PDF のバイト列
    # problems … 入らなかった値など（空ならそのまま使える）
    # placed_rows … 並びの項目ごとに、この紙に行の枠があった番号（0 始まり、row_offsets を足した通しの番号）
    Result = Data.define(:pdf, :problems, :placed_rows)

    # 配置の "repeat": { "count": N, "dx": 0, "dy": -18, "start_index": 0 } を N 個に展開する。
    # i 番目は x + dx*i, y + dy*i に置き、index は start_index + i になる。
    def self.expand_repeats(layout)
      layout.to_h do |field, placements|
        next [ field, placements ] if field.start_with?("_")

        expanded = Array(placements).flat_map do |placement|
          repeat = placement["repeat"]
          next [ placement ] unless repeat

          base = placement.except("repeat")
          Array.new(repeat.fetch("count")) do |i|
            base.merge(
              "x" => (base.fetch("x") + repeat.fetch("dx", 0) * i).round(2),
              "y" => (base.fetch("y") + repeat.fetch("dy", 0) * i).round(2),
              "index" => repeat.fetch("start_index", 0) + i
            )
          end
        end
        [ field, expanded ]
      end
    end

    # 文字が枠に入るかを確かめる。入るなら書く大きさ（pt）、8pt まで縮めても入らなければ nil。
    # 検査（max_length いっぱいの全角文字が入るか）でも使う。
    def self.fitting_size(text, placement, font_path)
      pdf = measuring_document(font_path)
      box = Prawn::Text::Box.new(Kinsoku.call(text), box_options(pdf, placement, [ 0, 0 ]))
      box.render(dry_run: true).empty? ? used_size(box) : nil
    end

    # 測るだけの（書き出さない）文書。フォントの読み込みが1回あたり約20msかかり、検査では何百回も呼ぶので、
    # フォントごとに1つ作って使い回す（TASK_20）。dry_run はフォントの大きさなどを元に戻すので、前の測りの影響は残らない。
    # Prawn の文書はスレッドをまたいで使えないので、スレッドごとに持つ。
    def self.measuring_document(font_path)
      documents = Thread.current[:form_pdf_measuring_documents] ||= {}
      documents[font_path.to_s] ||= Prawn::Document.new(page_size: "A4", margin: 0).tap do |pdf|
        pdf.font_families.update("Body" => { normal: font_path.to_s })
        pdf.font("Body")
      end
    end

    def self.box_options(pdf, placement, origin)
      size = placement.fetch("size", DEFAULT_SIZE).to_f
      {
        at: [ placement.fetch("x").to_f + origin[0], placement.fetch("y").to_f + origin[1] ],
        width: placement.fetch("width").to_f,
        height: (placement["height"] || size * LINE_HEIGHT_RATIO).to_f,
        size: size,
        min_font_size: [ placement.fetch("min_size", MIN_SIZE).to_f, MIN_SIZE ].max,
        overflow: :shrink_to_fit,
        align: placement.fetch("align", "left").to_sym,
        valign: placement.fetch("valign", "top").to_sym,
        leading: placement.fetch("leading", 0).to_f,
        document: pdf
      }
    end

    # Prawn は縮めたあとの大きさを公開していないので、内部の @font_size を読む（Prawn 2.5.0 で確認。上げるときは確かめる）
    def self.used_size(box) = box.instance_variable_get(:@font_size).to_f

    # background … 背景 PDF のバイト列。layout … 配置データ（Hash）。template … 問題に書く様式の名前
    def initialize(background:, layout:, font_path:, template: nil)
      @background = background
      @layout = self.class.expand_repeats(layout)
      @font_path = font_path.to_s
      @template = template
    end

    # data … 記入内容（項目名 → 値）。sheet … その様式の何枚目か（1 始まり）。
    # row_offsets … { "participants" => 60 } のように、並びの1行目が通しで何番目か（split の2枚目以降）
    def render(data, sheet: 1, row_offsets: {})
      @problems = []
      @placed_rows = Hash.new { |hash, key| hash[key] = Set.new }
      @sheet = sheet
      @row_offsets = row_offsets
      overlay = build_overlay do |pdf, page_no, origin|
        each_placement(page_no) { |field, placement| draw_placement(pdf, field, placement, data, origin) }
      end
      Result.new(pdf: merge(overlay), problems: @problems, placed_rows: @placed_rows.to_h)
    end

    # 背景に 10pt ごとの方眼と座標、配置データの枠（赤）を重ねる。新しい版の配置データを作るときに座標を調べる道具
    def grid(step: 10)
      overlay = build_overlay do |pdf, page_no, origin|
        draw_grid(pdf, background_pages[page_no - 1], step, origin)
        draw_boxes(pdf, page_no, origin)
      end
      merge(overlay)
    end

    private

    PageInfo = Data.define(:width, :height, :origin_x, :origin_y)

    def draw_placement(pdf, field, placement, data, origin)
      type = placement.fetch("type", "text")
      return problem("unknown_layout", field, placement, "知らない type「#{type}」") unless TYPES.include?(type)
      return draw_row_number(pdf, field, placement, origin) if type == "row_number"

      @placed_rows[field] << row_index(field, placement) if placement.key?("index")
      value = pick_value(data[field], placement)
      empty = !Condition.present?(value)
      draw_mask(pdf, placement, origin) if placement["mask"] || (type == "erase" && empty)
      return if type == "erase" || empty

      case type
      when "strike" then draw_strike(pdf, placement, origin) if value.to_s == placement.fetch("when").to_s
      when "check" then draw_check(pdf, placement, origin) if Array(value).map(&:to_s).include?(placement.fetch("when").to_s)
      when "circle" then draw_circle(pdf, placement, origin) if Array(value).map(&:to_s).include?(placement.fetch("when").to_s)
      else draw_value(pdf, field, placement, value, origin)
      end
    end

    def draw_value(pdf, field, placement, value, origin)
      text = format_value(field, placement, value)
      return if text.nil? || text.empty?

      draw_text(pdf, field, placement, "#{placement['prefix']}#{text}#{placement['suffix']}", origin)
    end

    def format_value(field, placement, value)
      name = placement["format"]
      return value.to_s if name.nil?
      unless Formats.known?(name)
        problem("unknown_layout", field, placement, "知らない format「#{name}」")
        return nil
      end

      Formats.apply(name, value)
    rescue ArgumentError, TypeError
      problem("invalid_value", field, placement, "「#{value}」を欄の形（#{name}）に直せない")
      nil
    end

    def draw_text(pdf, field, placement, text, origin)
      mode = placement.fetch("overflow", "wrap")
      return problem("unknown_layout", field, placement, "知らない overflow「#{mode}」") unless OVERFLOW_MODES.include?(mode)

      options = self.class.box_options(pdf, placement, origin)
      prepared = Kinsoku.call(text)
      rest = Prawn::Text::Box.new(prepared, options).render(dry_run: true)
      unless rest.empty?
        overflow = Kinsoku.strip(rest).length
        return problem("too_long", field, placement, "#{MIN_SIZE.to_i}pt まで縮めても枠に入らない（#{overflow} 字あふれる）")
      end

      Prawn::Text::Box.new(prepared, options).render
    end

    # 2枚目以降だけ、印字ずみの番号を白で隠して通しの番号を書く。1枚目は様式の印字のまま
    def draw_row_number(pdf, field, placement, origin)
      offset = @row_offsets.fetch(field, 0)
      return if offset.zero?

      draw_mask(pdf, placement, origin)
      draw_text(pdf, field, placement.merge("align" => placement.fetch("align", "center")), (placement.fetch("index") + offset + 1).to_s, origin)
    end

    def row_index(field, placement) = placement.fetch("index") + @row_offsets.fetch(field, 0)

    def problem(code, field, placement, message)
      row = placement.key?("index") ? row_index(field, placement) + 1 : nil
      @problems << Problem.new(code:, field:, row:, column: placement["key"], template: @template, sheet: @sheet, message:)
    end

    def pick_value(value, placement)
      value = value.is_a?(Array) ? value[placement["index"]] : nil if placement.key?("index")
      value = value.is_a?(Hash) ? value[placement["key"]] : nil if placement.key?("key")
      value
    end

    def each_placement(page_no)
      @layout.each do |field, placements|
        next if field.start_with?("_")

        Array(placements).each { |placement| yield field, placement if placement.fetch("page", 1) == page_no }
      end
    end

    # 書類の訂正の慣習に合わせ、既定は二重線（gap は 2 本の間隔。double: false で 1 本線）
    def draw_strike(pdf, placement, origin)
      gap = placement.fetch("gap", 2.4).to_f
      offsets = placement.fetch("double", true) ? [ -gap / 2, gap / 2 ] : [ 0 ]
      pdf.save_graphics_state do
        pdf.line_width(placement.fetch("line_width", 0.6).to_f)
        placement.fetch("lines").each do |x1, y1, x2, y2|
          offsets.each { |d| pdf.stroke_line([ x1 + origin[0], y1 + origin[1] + d ], [ x2 + origin[0], y2 + origin[1] + d ]) }
        end
      end
    end

    def draw_circle(pdf, placement, origin)
      pdf.save_graphics_state do
        pdf.line_width(placement.fetch("line_width", 0.8).to_f)
        pdf.stroke_ellipse([ placement.fetch("x").to_f + origin[0], placement.fetch("y").to_f + origin[1] ],
                           placement.fetch("rx").to_f, placement.fetch("ry").to_f)
      end
    end

    # フォントに ✓ の字形がなくても描けるよう、線で描く
    def draw_check(pdf, placement, origin)
      s = placement.fetch("size", 8).to_f
      cx = placement.fetch("x").to_f + origin[0]
      cy = placement.fetch("y").to_f + origin[1]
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

    # 枠と同じ範囲を白で塗る。罫線を消さないよう、枠は罫線の内側に取ること
    def draw_mask(pdf, placement, origin)
      height = (placement["height"] || placement.fetch("size", DEFAULT_SIZE).to_f * LINE_HEIGHT_RATIO).to_f
      pdf.save_graphics_state do
        pdf.fill_color("FFFFFF")
        pdf.fill_rectangle([ placement.fetch("x").to_f + origin[0], placement.fetch("y").to_f + origin[1] ], placement.fetch("width").to_f, height)
      end
      pdf.fill_color("000000")
    end

    def background_pages
      @background_pages ||= CombinePDF.parse(@background).pages.map do |page|
        x0, y0, x1, y1 = page.mediabox.map(&:to_f)
        PageInfo.new(width: x1 - x0, height: y1 - y0, origin_x: x0, origin_y: y0)
      end
    end

    # 背景と同じページ数・同じ大きさの「文字だけの PDF」を作る
    def build_overlay
      pdf = Prawn::Document.new(margin: 0, skip_page_creation: true, info: { Producer: "circle-docs form_pdf" })
      pdf.font_families.update("Body" => { normal: @font_path })
      background_pages.each_with_index do |info, i|
        # MediaBox の原点が (0,0) でない PDF に備えて、原点の分だけページを大きく取る
        pdf.start_new_page(size: [ info.width + info.origin_x, info.height + info.origin_y ], margin: 0)
        pdf.font("Body")
        yield pdf, i + 1, [ info.origin_x, info.origin_y ]
      end
      pdf.render
    end

    def merge(overlay_bytes)
      base = CombinePDF.parse(@background)
      over = CombinePDF.parse(overlay_bytes)
      base.pages.each_with_index { |page, i| page << over.pages[i] }
      base.to_pdf
    end

    def draw_grid(pdf, info, step, origin)
      ox, oy = origin
      pdf.save_graphics_state do
        (0..info.width).step(step) do |x|
          grid_line(pdf, (x % 50).zero?, [ ox + x, oy ], [ ox + x, oy + info.height ])
          grid_label(pdf, x, [ [ ox + x + 1, oy + 2 ], [ ox + x + 1, oy + info.height - 7 ] ]) if (x % 50).zero?
        end
        (0..info.height).step(step) do |y|
          grid_line(pdf, (y % 50).zero?, [ ox, oy + y ], [ ox + info.width, oy + y ])
          grid_label(pdf, y, [ [ ox + 2, oy + y + 1 ], [ ox + info.width - 14, oy + y + 1 ] ]) if (y % 50).zero?
        end
      end
      pdf.fill_color("000000")
      pdf.stroke_color("000000")
    end

    def grid_line(pdf, major, from, to)
      pdf.stroke_color(major ? "3366FF" : "99BBFF")
      pdf.line_width(major ? 0.4 : 0.1)
      pdf.stroke_line(from, to)
    end

    def grid_label(pdf, value, points)
      pdf.fill_color("3366FF")
      points.each { |at| pdf.draw_text(value.to_i.to_s, at:, size: 5) }
    end

    def draw_boxes(pdf, page_no, origin)
      pdf.save_graphics_state do
        pdf.stroke_color("FF0000")
        pdf.fill_color("FF0000")
        pdf.line_width(0.5)
        each_placement(page_no) { |field, placement| draw_box(pdf, field, placement, origin) }
      end
      pdf.fill_color("000000")
      pdf.stroke_color("000000")
    end

    def draw_box(pdf, field, placement, origin)
      case placement.fetch("type", "text")
      when "strike"
        placement.fetch("lines").each { |x1, y1, x2, y2| pdf.stroke_line([ x1 + origin[0], y1 + origin[1] ], [ x2 + origin[0], y2 + origin[1] ]) }
        x1, y1 = placement.fetch("lines").first
        pdf.draw_text("#{field}=#{placement['when']}", at: [ x1 + origin[0], y1 + origin[1] + 2 ], size: 4)
      when "check", "circle"
        x = placement.fetch("x").to_f + origin[0]
        y = placement.fetch("y").to_f + origin[1]
        s = placement.fetch("size", 8).to_f
        pdf.stroke_rectangle([ x - s / 2, y + s / 2 ], s, s)
        pdf.draw_text("#{field}=#{placement['when']}", at: [ x + s / 2 + 1, y ], size: 4)
      else
        x = placement.fetch("x").to_f + origin[0]
        y = placement.fetch("y").to_f + origin[1]
        height = (placement["height"] || placement.fetch("size", DEFAULT_SIZE).to_f * LINE_HEIGHT_RATIO).to_f
        pdf.stroke_rectangle([ x, y ], placement.fetch("width").to_f, height)
        pdf.draw_text(placement["format"] ? "#{field}:#{placement['format']}" : field, at: [ x, y + 1.5 ], size: 4)
      end
    end
  end
end
