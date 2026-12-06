require "test_helper"
require "fileutils"
require "tmpdir"
require "support/pdf_check_memo"

# 書類のまとまり（form_packages/）の検査のテスト。
# 本物の6つのまとまりが通ることと、わざと壊したまとまりが落ちることを確かめる（テスト設計 §3-4）。
class FormPackages::CheckerTest < ActiveSupport::TestCase
  ROOT = FormPackages::Checker.default_root
  KINDS = %w[clubhouse event_application event_report new_member_registration officer_registration withdrawal_notice].freeze

  test "6つのまとまりがすべて検査に通り、注意も出ない" do
    result = FormPackages::Checker.new.run

    assert_empty result.problems.map(&:to_s)
    assert_equal KINDS, Dir.children(ROOT).select { |name| File.directory?(ROOT.join(name)) }.sort
  end

  test "配置データが使う項目が、全部それぞれの定義ファイルにある" do
    Dir.glob(ROOT.join("*/v*/package.yml")).each do |path|
      outputs = FormPackages::Definition.new(YAML.safe_load_file(path)).output_keys
      Dir.glob(File.join(File.dirname(path), "templates", "*.json")).each do |layout|
        missing = JSON.parse(File.read(layout)).keys.reject { |key| key.start_with?("_") } - outputs.keys
        assert_empty missing, "#{layout} の項目が定義ファイルにない"
      end
    end
  end

  # 検査を1回流すのは重いので、学部と学科をまとめて確かめる
  test "学部・学科の対応表の短い名前が、学部・学科の欄に入らないと落ちる（全部の版で）" do
    long = { "faculty" => [ "架空開発学部" ], "department" => [ "架" * 11 ] }
    result = FormPackages::Checker.new(departments: long).run

    faculty = "項目「responsible_faculty」に自動で入る値（対応表の書類に書く学部名「架空開発学部」）が、8pt まで縮めても枠に入らない"
    department = "項目「responsible_department」に自動で入る値（対応表の書類に書く学科名「#{'架' * 11}」）が、8pt まで縮めても枠に入らない"
    %w[v1 v2 v3].each do |version|
      %w[sankanegai_gakunai sankanegai_gakugai].each do |name|
        assert_error result, "event_application/#{version}/templates/#{name}.json", faculty
        assert_error result, "event_application/#{version}/templates/#{name}.json", department unless version == "v1"
      end
    end
  end

  test "背景 PDF が足りないと落ちる" do
    result = check_broken { |dir| File.delete(dir.join("clubhouse/v1/templates/seiyakusho.pdf")) }

    assert_error result, "clubhouse/v1/templates", "様式「seiyakusho」の背景 PDF（seiyakusho.pdf）がない"
  end

  test "知らない部品の名前を書くと落ちる" do
    result = check_broken do |dir|
      edit_yaml(dir.join("clubhouse/v1/package.yml")) { |data| data["sections"][0]["fields"][0]["type"] = "slider" }
    end

    assert_error result, "clubhouse/v1/package.yml", "部品「slider」は知らない名前"
  end

  test "配置データにあって定義ファイルにない項目があると落ちる" do
    result = check_broken do |dir|
      edit_yaml(dir.join("clubhouse/v1/package.yml")) do |data|
        data["sections"][0]["fields"].reject! { |field| field["key"] == "clubhouse_room" }
      end
    end

    assert_error result, "clubhouse/v1/templates/clubhouse.json", "項目「clubhouse_room」が定義ファイルにない"
  end

  test "すでにある版のファイルを書き換えると落ちる" do
    result = check_broken do |dir|
      File.open(dir.join("withdrawal_notice/v1/templates/taibu.json"), "a") { |f| f.write("\n") }
    end

    assert_error result, "withdrawal_notice/v1", "控えた指紋と中身が違う"
    assert_equal 1, result.errors.size, "指紋のほかに落ちる理由はないはず"
  end

  test "すでにある版にファイルを足しても落ちる" do
    result = check_broken { |dir| FileUtils.touch(dir.join("withdrawal_notice/v1/templates/memo.txt")) }

    assert_error result, "withdrawal_notice/v1", "控えた指紋と中身が違う"
    assert_error result, "withdrawal_notice/v1/templates/memo.txt", "templates に書いていないファイル"
  end

  test "控えた版のフォルダを消すと落ちる" do
    result = check_broken { |dir| FileUtils.rm_rf(dir.join("clubhouse")) }

    assert_error result, "fingerprints.yml", "版「clubhouse/v1」のフォルダがない"
  end

  test "新しい版を足しても、指紋を控えるまでは落ち、控えると通る。古い版の指紋は変わらない" do
    Dir.mktmpdir do |tmp|
      root = copy_root(tmp)
      latest = latest_version(root, "clubhouse")
      fresh = "clubhouse/v#{latest + 1}"
      FileUtils.cp_r(root.join("clubhouse/v#{latest}"), root.join(fresh))
      edit_yaml(root.join(fresh, "package.yml")) { |data| data["version"] = latest + 1 }
      before = FormPackages::Fingerprint.load(root.join("fingerprints.yml"))

      assert_error FormPackages::Checker.new(root).run, fresh, "指紋が控えていない"

      added = FormPackages::Fingerprint.record_missing(root, root.join("fingerprints.yml"))
      after = FormPackages::Fingerprint.load(root.join("fingerprints.yml"))

      assert_equal [ fresh ], added.keys
      assert_equal before, after.except(fresh)
      assert_empty FormPackages::Checker.new(root).run.errors.map(&:to_s)
    end
  end

  test "版の番号が飛んでいたり、id や version がフォルダと合わないと落ちる" do
    latest = latest_version(ROOT, "clubhouse")
    result = check_broken do |dir|
      FileUtils.mv(dir.join("clubhouse/v#{latest}"), dir.join("clubhouse/v#{latest + 2}"))
      edit_yaml(dir.join("event_report/v1/package.yml")) { |data| data["id"] = "report" }
    end

    assert_error result, "clubhouse", "版の番号が飛んでいる（ない版：#{(1..latest + 1).map { |n| "v#{n}" }.drop(latest - 1).join('、')}）"
    assert_error result, "clubhouse/v#{latest + 2}/package.yml", "version（#{latest}）がフォルダの名前（v#{latest + 2}）と合っていない"
    assert_error result, "event_report/v1/package.yml", "id（\"report\"）がフォルダの名前（event_report）と合っていない"
  end

  test "知らない出どころ・動き・計算・条件の項目名を書くと落ちる" do
    result = check_broken do |dir|
      edit_yaml(dir.join("event_application/v1/package.yml")) do |data|
        data["auto"]["circle_name"] = "circle.nickname"
        data["on_confirm"] = [ "send_mail" ]
        data["computed"]["participant_count"]["calc"] = "average"
        data["templates"][0]["when"] = { "field" => "place", "equals" => "学内" }
      end
    end

    file = "event_application/v1/package.yml"
    assert_error result, file, "出どころ「circle.nickname」は知らない名前"
    assert_error result, file, "動き「send_mail」は知らない名前"
    assert_error result, file, "計算「average」は知らない名前"
    assert_error result, file, "templates の 1 番目 の when の field（\"place\"）が定義ファイルにない項目"
  end

  test "event.<項目名> は行事の申請にある項目だけ使える" do
    result = check_broken do |dir|
      edit_yaml(dir.join("event_report/v1/package.yml")) { |data| data["sections"][0]["fields"][0]["default"] = "event.title" }
    end

    assert_error result, "event_report/v1/package.yml", "event.title が、行事の申請の定義ファイルにない"
  end

  test "試し刷り用データに定義ファイルにない項目があると落ちる" do
    result = check_broken do |dir|
      path = dir.join("clubhouse/v1/sample.json")
      File.write(path, JSON.pretty_generate(JSON.parse(File.read(path)).merge("room" => "203")))
    end

    assert_error result, "clubhouse/v1/sample.json", "項目「room」が定義ファイルにない"
  end

  test "文字の入力欄に max_length がない、参加者に上限を書く、金額の表に上限がないと落ちる" do
    result = check_broken do |dir|
      edit_yaml(dir.join("event_application/v1/package.yml")) do |data|
        fields = data["sections"].flat_map { |section| section["fields"] }
        fields.find { |field| field["key"] == "event_name" }.delete("max_length")
        fields.find { |field| field["key"] == "participants" }["max"] = 60
        fields.find { |field| field["key"] == "leader_name" }.delete("max_length")
        fields.find { |field| field["key"] == "schedule" }["max_length"].delete("plan")
        budget = fields.find { |field| field["key"] == "budget" }
        budget.delete("max_amount")
        budget["max_length"].delete("income_detail")
      end
    end

    file = "event_application/v1/package.yml"
    assert_error result, file, "入力欄「event_name」 に「max_length」がない"
    assert_error result, file, "入力欄「participants」 に知らない項目「max」"
    assert_error result, file, "入力欄「leader_name」 は手入力ができるので max_length を書く"
    assert_error result, file, "入力欄「schedule」 の max_length に「plan」がない"
    assert_error result, file, "入力欄「budget」 に「max_amount」がない"
    assert_error result, file, "入力欄「budget」 の max_length に「income_detail」がない"
  end

  test "試し刷り用データが文字数や金額の上限を超えると落ちる" do
    result = check_broken do |dir|
      path = dir.join("event_application/v1/sample.json")
      sample = JSON.parse(File.read(path))
      sample["event_name"] = "架" * 43
      sample["budget_transport_amount"] = 10_000_000
      sample["schedule_day1"] = [ { "time" => "9:00", "plan" => "予" * 21 } ]
      File.write(path, JSON.pretty_generate(sample))
    end

    file = "event_application/v1/sample.json"
    assert_error result, file, "項目「event_name」が 43 字で、上限（42 字）を超えている"
    assert_error result, file, "項目「budget_transport_amount」の金額（10000000）が上限（9999999）を超えている"
    assert_error result, file, "項目「schedule_day1 の plan」が 21 字で、上限（20 字）を超えている"
  end

  test "背景 PDF が1ページでないと落ちる" do
    result = check_broken do |dir|
      path = dir.join("clubhouse/v1/templates/seiyakusho.pdf")
      doubled = CombinePDF.parse(File.binread(path))
      doubled << CombinePDF.parse(File.binread(path))
      File.binwrite(path, doubled.to_pdf)
    end

    assert_error result, "clubhouse/v1/templates/seiyakusho.pdf", "背景 PDF は1ページにする（2 ページある）"
  end

  test "背景 PDF が A4 縦でないと落ちる" do
    result = check_broken do |dir|
      File.binwrite(dir.join("clubhouse/v1/templates/seiyakusho.pdf"), Prawn::Document.new(page_size: "LETTER").render)
    end

    assert_error result, "clubhouse/v1/templates/seiyakusho.pdf", "背景 PDF は A4 縦にする（612.0 × 792.0 pt"
  end

  test "上限いっぱいの全角文字が 8pt まで縮めても枠に入らないと落ちる" do
    result = check_broken do |dir|
      edit_yaml(dir.join("clubhouse/v1/package.yml")) do |data|
        data["sections"].flat_map { |section| section["fields"] }.find { |field| field["key"] == "clubhouse_room" }["max_length"] = 300
      end
    end

    assert_error result, "clubhouse/v1/templates/clubhouse.json", "項目「clubhouse_room」の上限 300 字（全角）が、8pt まで縮めても枠に入らない"
  end

  test "試し刷り用データで PDF にできないと落ちる" do
    result = check_broken do |dir|
      path = dir.join("clubhouse/v1/sample.json")
      File.write(path, JSON.pretty_generate(JSON.parse(File.read(path)).merge("submitted_on" => "来週")))
    end

    assert_error result, "clubhouse/v1/sample.json", "試し刷りで PDF にできない：[clubhouse / 1枚目 / submitted_on] 「来週」を欄の形"
  end

  test "部品が組み立てる項目名" do
    field = { "key" => "budget", "type" => "money_table", "items" => { "transport" => "交通費" }, "funding" => [ "部費" ], "income" => true }

    assert_equal %w[budget_transport_amount budget_transport_detail budget_transport_funding budget_income_amount budget_income_detail budget_total],
                 FormPackages::Definition.new({}).field_outputs(field).keys
  end

  private

  # 本物のまとまりを一時フォルダに写し、ブロックで壊してから検査する
  def check_broken
    Dir.mktmpdir do |tmp|
      root = copy_root(tmp)
      yield root
      FormPackages::Checker.new(root).run
    end
  end

  def copy_root(tmp)
    FileUtils.cp_r(ROOT, tmp)
    Pathname(tmp).join(ROOT.basename)
  end

  # まとまりのいちばん新しい版の番号（版を足してもテストを直さなくてよいように）
  def latest_version(root, kind)
    Dir.children(root.join(kind)).filter_map { |name| name[/\Av(\d+)\z/, 1]&.to_i }.max
  end

  def edit_yaml(path)
    data = YAML.safe_load_file(path)
    yield data
    File.write(path, data.to_yaml)
  end

  def assert_error(result, where, message)
    found = result.errors.any? { |problem| problem.where == where.to_s && problem.message.include?(message) }
    assert found, "「#{where}: #{message}」のエラーが出ていない。出たもの：\n#{result.errors.map(&:to_s).join("\n")}"
  end
end
