require "test_helper"

# サークルのホーム（GET /api/v1/circles/:circle_id/home）。権限の表は permissions_test.rb。
#
# 架空のデータ（架空サークルA）：
#   行事 alpha_camp   … 8月に終わった。申請（alpha_camp_application）は確定していない（控えあり、開始日は控えにない）
#   行事 alpha_autumn … 11月1日に終わった。申請は確定ずみ、報告書はまだ
#   alpha_draft_application … 行事の申請の下書き（行事なし、開始日なし）
#   alpha_officer_report    … 役員届（管理者だけの種類。確定ずみ）
#   入部申請（申請中）1件、入部届がまだの部員1人、退部届がまだの人0人
class HomeTest < ActionDispatch::IntegrationTest
  setup { @alpha = circles(:alpha) }

  def home(person)
    sign_in_as users(person)
    api :get, "/api/v1/circles/#{@alpha.id}/home"
    assert_response :ok
  end

  def todo_types = json["todos"].map { |todo| todo["type"] }

  test "一般の部員：やることは報告がまだの行事と、確定していない申請。管理者の件数は出ない" do
    home(:member)
    assert_equal %w[event_report unconfirmed_application unconfirmed_application], todo_types
    report = json["todos"].first
    assert_equal [ events(:alpha_autumn).id, nil ], [ report.dig("event", "id"), report["report"] ]
    assert_equal "member", json["role"]
  end

  test "部長：入部申請の件数と入部届がまだの人数が先に出る。0件のもの（退部届）は出ない" do
    home(:president)
    assert_equal %w[join_requests entry_forms event_report unconfirmed_application unconfirmed_application], todo_types
    assert_equal [ 1, 1 ], json["todos"].first(2).map { |todo| todo["count"] }
    assert_equal "admin", json["role"]
  end

  test "全体の管理者は、部員でないサークルのホームも管理者と同じに見える" do
    home(:super_admin)
    assert_equal "super_admin", json["role"]
    assert_includes todo_types, "join_requests"
  end

  test "入部申請の件数に、ブロック中の人の申請は数えない。退部届がまだの人がいれば出る" do
    CircleBlock.create!(circle: @alpha, user: users(:other_circle_member), blocked_by: users(:president))
    memberships(:member_alpha_withdrawn).update!(withdrawal_form: :not_yet)
    home(:president)
    assert_equal %w[entry_forms withdrawal_forms], todo_types.first(2)
  end

  test "報告がまだ：報告書が下書きなら出て（報告書の番号つき）、確定したら消える" do
    report = Document.create!(circle: @alpha, kind: "event_report", event: events(:alpha_autumn), created_by: users(:member))
    home(:member)
    todo = json["todos"].find { |row| row["type"] == "event_report" }
    assert_equal({ "id" => report.id, "kind" => "event_report", "status" => "draft" }, todo["report"])

    report.update!(confirmed_at: Time.current)
    home(:member)
    assert_not_includes todo_types, "event_report"
  end

  test "報告がまだ：まだ終わっていない行事は出ない" do
    events(:alpha_autumn).update!(start_at: 1.day.from_now, end_at: 2.days.from_now)
    home(:member)
    assert_not_includes todo_types, "event_report"
  end

  test "確定していない申請：開始が近い順。過ぎたものはその後ろ、日のないものは最後" do
    later = application_starting(20.days.from_now, "架空の遠い行事")
    sooner = application_starting(3.days.from_now, "架空の近い行事")
    home(:member)
    rows = json["todos"].select { |todo| todo["type"] == "unconfirmed_application" }
    assert_equal [ sooner.id, later.id, documents(:alpha_camp_application).id, documents(:alpha_draft_application).id ],
                 rows.map { |row| row.dig("document", "id") }
    assert_equal "架空の近い行事", rows.first.dig("document", "title")
    assert_equal "架空の夏合宿（控え）", rows[2].dig("document", "title"), "控えがあれば控えの行事名"
    assert_nil rows.last["start_at"]
  end

  test "作成中の書類は確定していない書類を更新が新しい順に5件まで。総数も返す" do
    6.times { |index| application_starting(nil, "架空の行事#{index}") }
    home(:member)
    assert_equal 5, json["drafts"].size
    assert_equal 8, json["drafts_total"]
    assert(json["drafts"].all? { |row| row["status"] == "draft" })
    times = json["drafts"].map { |row| Time.iso8601(row["updated_at"]) }
    assert_equal times.sort.reverse, times
  end

  test "作成中の書類：まだ版のない報告書の題は、種類の名前でなく行事の名前" do
    report = Document.create!(circle: @alpha, kind: "event_report", event: events(:alpha_autumn), created_by: users(:member))
    home(:member)
    row = json["drafts"].find { |draft| draft["id"] == report.id }
    assert_equal [ "架空の確定ずみ行事", "報告書・会計報告" ], row.values_at("title", "kind_name")
  end

  test "最近の動きは版の新しい順に4件まで。一般の部員には管理者だけの書類（役員届）の動きを出さない" do
    home(:president)
    assert_operator json["recent_activity"].size, :<=, 4
    assert_includes json["recent_activity"].map { |row| row.dig("document", "kind") }, "officer_registration"
    first = json["recent_activity"].first
    assert_equal %w[author created_at document kind message number], first.keys.sort

    home(:member)
    assert_not_includes json["recent_activity"].map { |row| row.dig("document", "kind") }, "officer_registration"
    assert_not_includes json["drafts"].map { |row| row["kind"] }, "officer_registration"
  end

  test "やることが1つもなければ空の並び" do
    sign_in_as users(:other_circle_member)
    api :get, "/api/v1/circles/#{circles(:beta).id}/home"
    assert_response :ok
    assert_equal [ [], [], 0, [] ], json.values_at("todos", "drafts", "drafts_total", "recent_activity")
  end

  private

  # 開始日時を入れて保存した、行事の申請の下書き
  def application_starting(start_at, name)
    event = @alpha.events.create!(created_by: users(:member))
    document = @alpha.documents.create!(kind: "event_application", event: event, created_by: users(:member))
    content = { "event_name" => name }
    content["start_at"] = start_at.iso8601 if start_at
    DocumentVersion.create!(document: document, number: 1, kind: "save", content: content, template_set: "v3",
                            author: users(:member), author_name: users(:member).name)
    document
  end
end
