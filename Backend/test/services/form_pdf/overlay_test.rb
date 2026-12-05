require "test_helper"

# 様式1枚に重ねる部品（FormPdf::Overlay）と、禁則・値の形・条件の小さな部品のテスト。
class FormPdf::OverlayTest < ActiveSupport::TestCase
  include PdfTestHelpers

  BACKGROUND = FormPdf::Builder.default_root.join("event_report/v2/templates/houkoku.pdf")
  FONT = Rails.application.config.x.form_pdf_font

  test "禁則：行の頭に「、」「。」「っ」などが来ない" do
    # Prawn は1つのフォントの33種類目の文字に 0x20（空白）の番号を振り、PDF から読み出すと空白に見える（印字は正しい）。
    # 文字の並びを確かめるため、32種類までの文字で作る
    text = "あいうえおかきくけこ、さしすせそ。たちつてとっなにぬね「の」" * 6
    page = render_page({ "x" => 100, "y" => 700, "width" => 100, "height" => 300, "size" => 10 }, text)
    lines = runs_in_box(page, 99, 201, 701, 399).group_by { |run| run.y.round(1) }.sort_by { |y, _| -y }.map { |_, runs| runs.map(&:text).join }

    assert_operator lines.size, :>, 5
    assert_equal text, lines.join, "文字が欠けたり増えたりしていない"
    lines.drop(1).each { |line| assert_not FormPdf::Kinsoku::NO_LINE_START.include?(line[0]), "行頭が「#{line[0]}」: #{line}" }
    lines.each { |line| assert_not FormPdf::Kinsoku::NO_LINE_END.include?(line[-1]), "行末が「#{line[-1]}」" }
  end

  test "禁則の下ごしらえ：英数字の並びと空白のまわりには印を入れない" do
    assert_equal "ABC 123", FormPdf::Kinsoku.call("ABC 123")
    assert_equal "第​3​回", FormPdf::Kinsoku.call("第3回")
    assert_equal "あ、​い", FormPdf::Kinsoku.call("あ、い")
    assert_equal "あ​（い）", FormPdf::Kinsoku.call("あ（い）")
    assert_equal "ABC", FormPdf::Kinsoku.strip(FormPdf::Kinsoku.call("ABC"))
  end

  test "U+200B は PDF の文字に残らない" do
    page = render_page({ "x" => 100, "y" => 700, "width" => 300, "height" => 20, "size" => 10 }, "見本の文字")

    assert_not page.text.include?("​")
    assert_includes page.text, "見本の文字"
  end

  test "入る大きさを返し、8pt でも入らなければ nil" do
    placement = { "x" => 0, "y" => 100, "width" => 80, "height" => 14, "size" => 10 }

    assert_equal 10.0, FormPdf::Overlay.fitting_size("国" * 8, placement, FONT)
    assert_in_delta 8.0, FormPdf::Overlay.fitting_size("国" * 10, placement, FONT), 0.5
    assert_nil FormPdf::Overlay.fitting_size("国" * 11, placement, FONT)
    assert_nil FormPdf::Overlay.fitting_size("国" * 11, placement.merge("min_size" => 6), FONT), "配置データの min_size が小さくても 8pt より縮めない"
  end

  test "repeat を行ごとの配置に展開し、index を振る" do
    layout = { "_note" => "メモ", "rows" => [ { "key" => "name", "x" => 10, "y" => 100, "repeat" => { "count" => 3, "dy" => -20, "start_index" => 30 } } ] }
    rows = FormPdf::Overlay.expand_repeats(layout)["rows"]

    assert_equal [ [ 100, 30 ], [ 80, 31 ], [ 60, 32 ] ], rows.map { |row| [ row["y"], row["index"] ] }
    assert_equal "メモ", FormPdf::Overlay.expand_repeats(layout)["_note"]
  end

  test "〇囲み：値が when と等しいときだけ楕円を描く" do
    layout = { "choice" => [ { "type" => "circle", "when" => "A", "x" => 200, "y" => 500, "rx" => 12, "ry" => 8 } ] }
    with_circle = render(layout, { "choice" => "A" })
    without = render(layout, { "choice" => "B" })

    assert_operator with_circle.pdf.bytesize, :>, without.pdf.bytesize
    assert_match(/ c$/, pdf_pages(with_circle.pdf).first.raw_content.lines.grep(/ c\n/).last.to_s.chomp)
  end

  test "知らない type や format は問題として返す" do
    result = render({ "a" => [ { "type" => "stamp", "x" => 0, "y" => 0 } ], "b" => [ { "format" => "era", "x" => 0, "y" => 100, "width" => 50, "height" => 14 } ] },
                    { "a" => "1", "b" => "2027-01-01" })

    assert_equal %w[unknown_layout unknown_layout], result.problems.map(&:code)
  end

  test "値の形の変換" do
    assert_equal "9", FormPdf::Formats.apply("wareki_year", "2027-04-12")
    assert_equal "令和9年4月12日（月）", FormPdf::Formats.apply("wareki_date_wday", "2027-04-12")
    assert_equal "05", FormPdf::Formats.apply("minute", "2027-04-12T13:05")
    assert_equal "0000", FormPdf::Formats.apply("phone3", "090-1111-0000")
    assert_equal "9,999,999円", FormPdf::Formats.apply("yen", 9_999_999)
    assert_equal "0", FormPdf::Formats.apply("number", "0")
    assert_equal "37名", FormPdf::Formats.apply("people", 37)
    assert_raises(ArgumentError) { FormPdf::Formats.apply("yen", -1) }
    assert_raises(ArgumentError) { FormPdf::Formats.apply("day", "来週") }
  end

  test "様式を出す条件" do
    data = { "campus" => "学内", "members" => [ { "name" => "a" } ] * 61, "day3" => "", "count" => "5" }

    assert FormPdf::Condition.match?({ "field" => "campus", "equals" => "学内" }, data)
    assert FormPdf::Condition.match?({ "field" => "members", "more_than" => 60 }, data)
    assert_not FormPdf::Condition.match?({ "field" => "day3", "present" => true }, data)
    assert FormPdf::Condition.match?({ "field" => "count", "more_than" => 4 }, data)
    assert FormPdf::Condition.match?({ "all" => [ { "field" => "campus", "equals" => "学内" }, { "any" => [ { "field" => "day3", "present" => true }, { "field" => "count", "more_than" => 1 } ] } ] }, data)
    assert FormPdf::Condition.match?(nil, data)
  end

  test "問題は API の details に入れられる形になる" do
    problem = FormPdf::Problem.new(code: "too_long", field: "participants", row: 61, column: "name", template: "sankanegai_meibo", sheet: 2, message: "入らない")

    assert_equal({ code: "too_long", field: "participants", row: 61, column: "name", template: "sankanegai_meibo", sheet: 2, message: "入らない" }, problem.to_h)
    assert_equal({ code: "too_long", field: "event_name", message: "入らない" }, FormPdf::Problem.new(code: "too_long", field: "event_name", message: "入らない").to_h)
    assert_includes FormPdf::Problem::CODES.keys, problem.code
  end

  private

  def render(layout, data, background: File.binread(BACKGROUND))
    FormPdf::Overlay.new(background:, layout:, font_path: FONT).render(data)
  end

  # 何も印字されていない A4 の紙（背景の文字がまざらないように）
  def blank_background = Prawn::Document.new(page_size: "A4", margin: 0).render

  def render_page(placement, text)
    result = render({ "body" => [ placement ] }, { "body" => text }, background: blank_background)
    assert_empty result.problems
    pdf_pages(result.pdf).first
  end
end
