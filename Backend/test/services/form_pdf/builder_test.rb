require "test_helper"

# 書類の PDF を作る部品（FormPdf::Builder）のテスト。PDF から文字と位置を読み出して確かめる（テスト設計 §3-4）。
class FormPdf::BuilderTest < ActiveSupport::TestCase
  include PdfTestHelpers

  ROOT = FormPdf::Builder.default_root
  VERSIONS = Dir.glob(ROOT.join("*/v*")).map { |dir| dir.split("/").last(2) }.sort

  test "全部のまとまりの全部の版が、sample.json から PDF になり、出る様式1つが1ページになる" do
    assert_operator VERSIONS.size, :>=, 12

    VERSIONS.each do |kind, version|
      builder = FormPdf::Builder.new(kind:, version:, data: sample(kind, version))
      pages = pdf_pages(builder.render)

      assert_equal builder.template_names.size, pages.size, "#{kind}/#{version}"
      pages.each do |page|
        _, _, width, height = page.attributes[:MediaBox].map(&:to_f)
        assert_in_delta 595.28, width, 1.0, "#{kind}/#{version} は A4"
        assert_in_delta 841.89, height, 1.0, "#{kind}/#{version} は A4"
      end
    end
  end

  test "記入した値が、配置データどおりの枠の中に文字として入っている（各まとまりの一番新しい版）" do
    latest_versions.each do |kind, version|
      data = sample(kind, version)
      builder = FormPdf::Builder.new(kind:, version:, data:)
      pages = pdf_pages(builder.render)
      builder.template_names.each_with_index do |name, i|
        each_text_placement(kind, version, name) do |field, placement|
          expected = expected_text(data, field, placement)
          next if expected.nil?

          assert_includes text_in_box(pages[i], placement), expected.gsub(/\s/, ""), "#{kind}/#{version} #{name} の #{field}#{placement['index'] && "[#{placement['index']}]"}"
        end
      end
    end
  end

  test "日付は和暦に直り、金額は3桁ごとに区切られる" do
    data = sample("event_application", "v3").merge("submitted_on" => "2027-04-12", "budget_other_amount" => 1_234_567)
    pages = pdf_pages(FormPdf::Builder.new(kind: "event_application", version: "v3", data:).render)
    texts = pages.flat_map { |page| text_runs(page).map(&:text) }

    assert_includes texts, "9" # 令和9年
    assert_includes texts.join, "1,234,567"
  end

  test "行事か集会かの使わない方に二重線を引き、予算書の財源に ✓ を描く" do
    lines = {}
    %w[行事 集会].each do |kind|
      data = sample("event_application", "v3").merge("event_kind" => kind)
      lines[kind] = line_segments(pdf_pages(FormPdf::Builder.new(kind: "event_application", version: "v3", data:).render).first)
    end
    layout = layout("event_application", "v3", "sankanegai_gakunai")
    strikes = layout["event_kind"].select { |p| p["type"] == "strike" }
    strikes.each do |strike|
      x1, y1, x2, = strike["lines"].first
      target = strike["when"]
      other = (%w[行事 集会] - [ target ]).first
      assert lines[target].any? { |seg| (seg[0] - x1).abs < 0.01 && (seg[1] - y1).abs <= 3 && (seg[2] - x2).abs < 0.01 }, "#{target} のとき二重線がある"
      assert lines[other].none? { |seg| (seg[0] - x1).abs < 0.01 && (seg[1] - y1).abs <= 3 && (seg[2] - x2).abs < 0.01 }, "#{other} のときは引かない"
    end
  end

  test "役員の行に人がいないと、その行の印字された役名を白で消す" do
    data = sample("officer_registration", "v2")
    erase = layout("officer_registration", "v2", "yakuin")["officers"].find { |p| p["type"] == "erase" && data["officers"][p["index"]].nil? }
    assert erase, "sample に空の行がある前提"

    rects = rectangles(pdf_pages(FormPdf::Builder.new(kind: "officer_registration", version: "v2", data:).render).first)
    expected = [ erase["x"], erase["y"] - erase["height"], erase["width"], erase["height"] ]
    assert rects.any? { |rect| rect.zip(expected).all? { |a, b| (a - b).abs < 0.01 } }, "人のいない行に白い四角がある"

    data["officers"][erase["index"]] = { "role" => "副部長", "position" => "X0000009", "name" => "見本 次郎", "phone" => "090-0000-0009" }
    rects = rectangles(pdf_pages(FormPdf::Builder.new(kind: "officer_registration", version: "v2", data:).render).first)
    assert rects.none? { |rect| rect.zip(expected).all? { |a, b| (a - b).abs < 0.01 } }, "人がいれば消さない"
  end

  test "定義ファイルの when にしたがって様式を選ぶ" do
    base = sample("event_application", "v3")

    assert_equal %w[sankanegai_gakunai sankanegai_meibo sankanegai_koudou sankanegai_koudou2 sankanegai_yosan shisetsu_negai],
                 FormPdf::Builder.new(kind: "event_application", version: "v3", data: base).template_names
    assert_equal %w[sankanegai_gakugai sankanegai_meibo sankanegai_koudou sankanegai_yosan],
                 FormPdf::Builder.new(kind: "event_application", version: "v3",
                                      data: base.merge("campus" => "学外", "schedule_day3_date" => "", "schedule_day3" => [], "facility_use" => "使わない")).template_names
  end

  test "人員登録は61人以上で ②-3（61～120）の様式を足し、121人目からはエラーにする" do
    base = sample("officer_registration", "v2")
    names = ->(n) { FormPdf::Builder.new(kind: "officer_registration", version: "v2", data: base.merge("members" => people(n))).template_names }

    assert_equal %w[yakuin jinin_1], names.call(60)
    assert_equal %w[yakuin jinin_1 jinin_2], names.call(61)

    error = assert_raises(FormPdf::ContentError) do
      FormPdf::Builder.new(kind: "officer_registration", version: "v2", data: base.merge("members" => people(121))).render
    end
    assert_equal [ { code: "too_many_rows", field: "members", row: 121 } ], error.details.map { |d| d.slice(:code, :field, :row) }
  end

  test "名簿は60人ごとに次の紙を足し、2枚目の番号は 61 から始まる" do
    data = sample("event_application", "v3").merge("participants" => people(75))
    builder = FormPdf::Builder.new(kind: "event_application", version: "v3", data:)
    pages = pdf_pages(builder.render)
    meibo = builder.template_names.index("sankanegai_meibo")
    layout = FormPdf::Overlay.expand_repeats(layout("event_application", "v3", "sankanegai_meibo"))
    numbers = layout["participants"].select { |p| p["type"] == "row_number" }
    names = layout["participants"].select { |p| p["key"] == "name" }

    assert_equal builder.template_names.size + 1, pages.size
    # 2枚目は、印字の番号（1〜60）を白で隠し、その上に通しの番号を書く（印字の文字は PDF の中には残る）
    assert_includes texts_in(pages[meibo + 1], numbers[0]), "61"
    assert_includes texts_in(pages[meibo + 1], numbers[59]), "120"
    assert masked?(pages[meibo + 1], numbers[0])
    assert_equal "見本61郎", text_in_box(pages[meibo + 1], names[0])
    assert_equal "見本75郎", text_in_box(pages[meibo + 1], names[14])
    assert_equal "", text_in_box(pages[meibo + 1], names[15])
    assert_equal "見本60郎", text_in_box(pages[meibo], names[59])
    # 1枚目の番号は様式の印字のまま（重ねて書かないので「1」は背景の1つだけ）
    assert_equal %w[1], texts_in(pages[meibo], numbers[0])
    assert_not masked?(pages[meibo], numbers[0])
  end

  test "名簿の紙の枚数：0人と60人は1枚、61人と120人は2枚、121人は3枚" do
    { 0 => 1, 60 => 1, 61 => 2, 120 => 2, 121 => 3 }.each do |count, sheets|
      data = sample("event_application", "v3").merge("participants" => people(count))
      builder = FormPdf::Builder.new(kind: "event_application", version: "v3", data:)

      assert_equal builder.template_names.size - 1 + sheets, pdf_pages(builder.render).size, "#{count} 人"
    end
  end

  test "新入部員登録届は40人ごとに次の紙を足し、2枚目の番号は 41 から始まる" do
    data = sample("new_member_registration", "v3").merge("new_members" => people(41))
    pages = pdf_pages(FormPdf::Builder.new(kind: "new_member_registration", version: "v3", data:).render)
    numbers = FormPdf::Overlay.expand_repeats(layout("new_member_registration", "v3", "shinnyu"))["new_members"].select { |p| p["type"] == "row_number" }

    assert_equal 2, pages.size
    assert_includes texts_in(pages[1], numbers[0]), "41"
    assert_includes texts_in(pages[1], numbers[39]), "80"
    assert masked?(pages[1], numbers[39])
  end

  test "番号の欄がない古い版（v2）では、2枚目が要る人数をエラーにする" do
    error = assert_raises(FormPdf::ContentError) do
      FormPdf::Builder.new(kind: "event_application", version: "v2", data: sample("event_application", "v2").merge("participants" => people(61))).render
    end

    assert_equal [ { code: "no_row_numbers", field: "participants", row: 61, template: "sankanegai_meibo", sheet: 2 } ],
                 error.details.map { |d| d.except(:message) }
  end

  test "古い版の書類は、その版のフォルダの様式で出る" do
    data = sample("new_member_registration", "v1")
    x = {}
    %w[v1 v2].each do |version|
      page = pdf_pages(FormPdf::Builder.new(kind: "new_member_registration", version:, data:).render).first
      x[version] = text_runs(page).find { |run| run.text == data["new_members"][0]["name"].delete(" ") || run.text == data["new_members"][0]["name"] }&.x
    end

    assert x["v1"] && x["v2"]
    assert_operator x["v1"], :<, x["v2"], "v1 は名前を左寄せ、v2 は中央寄せ"
  end

  test "決められた大きさで入らない名前は 8pt まで縮めて出す" do
    name = "国" * 14
    data = sample("event_application", "v3").merge("participants" => [ { "student_id" => "X1000000", "name" => name } ])
    builder = FormPdf::Builder.new(kind: "event_application", version: "v3", data:)
    page = pdf_pages(builder.render)[builder.template_names.index("sankanegai_meibo")]
    box = FormPdf::Overlay.expand_repeats(layout("event_application", "v3", "sankanegai_meibo"))["participants"].find { |p| p["key"] == "name" }
    runs = runs_in_box(page, box["x"] - 1, box["x"] + box["width"] + 1, box["y"] + 1, box["y"] - box["height"] - 1)

    assert_equal name, runs.map(&:text).join, "名前が欠けずに枠の中に出ている"
    runs.each do |run|
      assert_operator run.size, :<, 10.01, "決められた大きさ（10.01pt）より小さい"
      assert_operator run.size, :>=, 8.0, "8pt より小さくしない"
    end
  end

  test "8pt でも入らない値は PDF を作らず、どの項目の何行目かを返す" do
    data = sample("event_application", "v3")
    data["participants"] = people(3)
    data["participants"][1]["name"] = "国" * 40
    data["event_name"] = "国" * 300

    error = assert_raises(FormPdf::ContentError) { FormPdf::Builder.new(kind: "event_application", version: "v3", data:).render }
    details = error.details

    assert_includes details, { code: "too_long", field: "participants", row: 2, column: "name", template: "sankanegai_meibo", sheet: 1,
                               message: details.find { |d| d[:field] == "participants" }[:message] }
    assert details.any? { |d| d[:code] == "too_long" && d[:field] == "event_name" && d[:template] == "sankanegai_gakunai" }
    assert details.all? { |d| d[:message].include?("8pt まで縮めても枠に入らない") }
  end

  test "予定の行が様式の行数を超えると、何行目からかを返す" do
    data = sample("event_application", "v3").merge("schedule_day1" => Array.new(25) { |i| { "time" => "#{i % 24}:00", "plan" => "予定#{i + 1}" } })

    error = assert_raises(FormPdf::ContentError) { FormPdf::Builder.new(kind: "event_application", version: "v3", data:).render }
    assert_equal [ { code: "too_many_rows", field: "schedule_day1", row: 25 } ], error.details.map { |d| d.slice(:code, :field, :row) }
  end

  test "日付に直せない値は invalid_value で返す" do
    data = sample("event_application", "v3").merge("submitted_on" => "来週")

    error = assert_raises(FormPdf::ContentError) { FormPdf::Builder.new(kind: "event_application", version: "v3", data:).render }
    assert error.details.all? { |d| d[:code] == "invalid_value" && d[:field] == "submitted_on" }
  end

  test "種類や版の名前がおかしいと PackageNotFound" do
    [ [ "../config", "v1" ], [ "nothing", "v1" ], [ "clubhouse", "v99" ], [ "clubhouse", "../v1" ] ].each do |kind, version|
      assert_raises(FormPdf::PackageNotFound, "#{kind} #{version}") { FormPdf::Builder.new(kind:, version:, data: {}) }
    end
    assert_equal "v3", FormPdf::Builder.latest_version("event_application")
    assert_nothing_raised { FormPdf::Builder.new(kind: "clubhouse", version: 1, data: {}) }
  end

  private

  def sample(kind, version) = JSON.parse(File.read(ROOT.join(kind, version, "sample.json")))
  def layout(kind, version, name) = JSON.parse(File.read(ROOT.join(kind, version, "templates", "#{name}.json")))

  def latest_versions
    VERSIONS.group_by(&:first).map { |kind, versions| [ kind, versions.max_by { |_, v| v.delete("v").to_i }.last ] }
  end

  def texts_in(page, box)
    runs_in_box(page, box["x"] - 1, box["x"] + box["width"] + 1, box["y"] + 1, box["y"] - box["height"] - 1).map(&:text)
  end

  def masked?(page, box)
    expected = [ box["x"], box["y"] - box["height"], box["width"], box["height"] ]
    rectangles(page).any? { |rect| rect.zip(expected).all? { |a, b| (a - b).abs < 0.01 } }
  end

  def people(count) = Array.new(count) { |i| { "student_id" => "X#{1_000_000 + i + 1}", "name" => "見本 #{i + 1}郎" } }

  def each_text_placement(kind, version, name)
    FormPdf::Overlay.expand_repeats(layout(kind, version, name)).each do |field, placements|
      next if field.start_with?("_")

      placements.each { |placement| yield field, placement if placement.fetch("type", "text") == "text" }
    end
  end

  def expected_text(data, field, placement)
    value = data[field]
    value = value.is_a?(Array) ? value[placement["index"]] : nil if placement.key?("index")
    value = value.is_a?(Hash) ? value[placement["key"]] : nil if placement.key?("key")
    return nil unless FormPdf::Condition.present?(value)

    text = placement["format"] ? FormPdf::Formats.apply(placement["format"], value) : value.to_s
    "#{placement['prefix']}#{text}#{placement['suffix']}"
  end
end
