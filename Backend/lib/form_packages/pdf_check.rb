require "json"

# 書類のまとまりの検査のうち、PDF を作って確かめる3つ（TASK_10。「書類のまとまりの設計」§2-5 の表の 用紙・文字数・試し刷り）。
# Checker が、ほかの検査に通った版ごとに呼ぶ。
#   用紙     … 背景 PDF が A4 縦で1ページ（向きの指定 /Rotate もない）
#   文字数   … 定義ファイルの上限（max_length）いっぱいの全角文字が、紙の上で 8pt まで縮めれば枠に入る。金額は上限の金額で確かめる
#   試し刷り … sample.json で、出る様式が全部 PDF になる
module FormPackages
  class PdfCheck
    A4 = [ 595.28, 841.89 ].freeze
    A4_TOLERANCE = 1.0 # pt。書き出した環境の丸めの分
    FULL_WIDTH = "国" # 全角の幅の文字（IPAex明朝では全角はみな同じ幅）

    attr_reader :errors

    # version … Checker が読んだ版（kind、number、where、dir、definition）
    def initialize(version, root:, font_path: Rails.application.config.x.form_pdf_font)
      @version = version
      @root = root
      @font_path = font_path
      @errors = []
    end

    def run
      templates.each do |name|
        check_paper(name)
        check_lengths(name)
      end
      check_sample if @errors.empty?
      self
    end

    private

    def where = @version[:where]
    def templates = @version[:definition].templates.map { |t| t["file"] }

    def check_paper(name)
      path = File.join(@version[:dir], "templates", "#{name}.pdf")
      pages = CombinePDF.parse(File.binread(path)).pages
      return error("#{where}/templates/#{name}.pdf", "背景 PDF は1ページにする（#{pages.size} ページある）") unless pages.size == 1

      x0, y0, x1, y1 = pages.first.mediabox.map(&:to_f)
      width = x1 - x0
      height = y1 - y0
      unless (width - A4[0]).abs <= A4_TOLERANCE && (height - A4[1]).abs <= A4_TOLERANCE
        error("#{where}/templates/#{name}.pdf", format("背景 PDF は A4 縦にする（%.1f × %.1f pt。A4 は 595.3 × 841.9）", width, height))
      end
      rotate = pages.first[:Rotate].to_i
      error("#{where}/templates/#{name}.pdf", "背景 PDF に向きの指定（/Rotate #{rotate}）がある。座標がずれるので書き出し直す") unless rotate.zero?
    rescue StandardError => e
      error("#{where}/templates/#{name}.pdf", "背景 PDF として読めない（#{e.class}）")
    end

    # 上限いっぱいの文字が入るか。同じ形の枠（名簿の行など）は1回だけ確かめる
    def check_lengths(name)
      limits = @version[:definition].limits
      layout = FormPdf::Overlay.expand_repeats(JSON.parse(File.read(File.join(@version[:dir], "templates", "#{name}.json"))))
      layout.each do |field, placements|
        next if field.start_with?("_") || !limits.key?(field)

        Array(placements).uniq { |p| p.except("x", "y", "index") }.each do |placement|
          next unless placement.fetch("type", "text") == "text"

          text, label = longest_text(field, placement, limits[field])
          next if text.nil?

          text = "#{placement['prefix']}#{text}#{placement['suffix']}"
          next if FormPdf::Overlay.fitting_size(text, placement, @font_path)

          error("#{where}/templates/#{name}.json", "項目「#{field}」の#{label}が、#{FormPdf::Overlay::MIN_SIZE.to_i}pt まで縮めても枠に入らない")
        end
      end
    end

    # [上限いっぱいの文字, 説明] を返す。確かめるものがなければ nil
    def longest_text(field, placement, limit)
      case limit
      when Integer
        [ FULL_WIDTH * limit, "上限 #{limit} 字（全角）" ]
      when Hash
        if limit.key?(:amount)
          amount = limit[:amount]
          [ placement["format"] ? FormPdf::Formats.apply(placement["format"], amount) : amount.to_s, "上限の金額 #{amount}" ]
        elsif (length = limit[placement["key"]])
          [ FULL_WIDTH * length, "列「#{placement['key']}」の上限 #{length} 字（全角）" ]
        end
      end
    end

    def check_sample
      data = JSON.parse(File.read(File.join(@version[:dir], "sample.json")))
      FormPdf::Builder.new(kind: @version[:kind], version: @version[:number], data:, root: @root, font_path: @font_path).render
    rescue FormPdf::ContentError => e
      e.problems.each { |problem| error("#{where}/sample.json", "試し刷りで PDF にできない：#{problem}") }
    rescue StandardError => e
      error("#{where}/sample.json", "試し刷りの途中で止まった（#{e.class}: #{e.message.lines.first&.strip}）")
    end

    def error(place, message) = @errors << [ place, message ]
  end
end
