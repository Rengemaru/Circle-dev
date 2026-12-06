require "test_helper"
require "support/document_api_helpers"

# 複製（POST /documents/:id/duplicate）。複製できるのは行事の申請だけ（開発者の決定・2026-12-06）。
class DocumentDuplicateTest < ActionDispatch::IntegrationTest
  include DocumentApiHelpers

  setup { Department.table = { "99" => { "faculty" => "架空学部", "department" => "架空学科", "faculty_short" => "架空", "department_short" => "架空" } } }
  teardown { Department.table = nil }

  test "行事の申請を複製すると、内容を写した下書きと、新しい行事ができる。元の書類は変わらない" do
    sign_in_as users(:member)
    source = saved_application
    source_event = Document.find(source).event_id

    assert_difference -> { Document.count } => 1, -> { Event.count } => 1, -> { DocumentVersion.count } => 1,
                      -> { AuditLog.where(action: "duplicate_document").count } => 1 do
      api :post, "/api/v1/documents/#{source}/duplicate"
    end
    assert_response :created
    copy = json["document"]
    assert_not_equal source, copy["id"]
    assert_not_equal source_event, copy["event_id"]
    assert_equal [ "draft", 1, "v3", "version", nil ], copy.values_at("status", "version", "template_set", "content_source", "template_change")
    assert_equal users(:member).id, copy["created_by"]["id"]
    assert_equal [ "架空の秋の交流会", "架空キャンパス 1号館", 4000, 2, "架空サークルA" ],
                 copy["content"].values_at("event_name", "venue", "budget_total", "participant_count", "circle_name")
    assert_equal %w[9900001 9900003], copy["content"]["participants"].map { |row| row["student_id"] }
    assert_equal [ { "time" => "10:00", "plan" => "集合" } ], copy["content"]["schedule_day1"]
    assert_equal [ { "time" => "16:30", "plan" => "解散" } ], copy["content"]["schedule_day2"], "行動予定の行（時刻と予定）はそのまま"

    # 日付は空にする（開発者の決定・2026-12-06 TASK_23）。空の日付は入力もれ
    assert_equal [ nil, nil, nil, "", "", nil ],
                 copy["content"].values_at("start_at", "end_at", "submitted_on", "schedule_day1_date", "schedule_day2_date", "facility_duration")
    assert_equal %w[start_at end_at submitted_on], copy["missing"].map { |item| item["field"] }
    assert_equal [ %w[いつ・どこで start_at 開始日時], %w[いつ・どこで end_at 終了日時], %w[提出 submitted_on 提出日] ],
                 json["cleared_fields"].map { |item| item.values_at("section", "field", "label") }

    version = Document.find(copy["id"]).latest_version
    assert_equal [ "save", "「架空の秋の交流会」を複製しました（日付は空にしました）", "架空 三子" ], [ version.kind, version.message, version.author_name ]
    log = AuditLog.where(action: "duplicate_document").last
    assert_equal [ copy["id"], source, "架空の秋の交流会" ], [ log.target_id, log.detail["source_document_id"], log.detail["title"] ]
    assert_equal [ 1, source_event ], Document.find(source).then { |document| [ document.versions.size, document.event_id ] }

    # 複製した下書きは、日付が空のまま（2日目の行があっても）直して保存できる
    save_version(copy["id"], kind: "save", base_version: 1, content: copy["content"].merge("event_name" => "架空の秋の交流会（2回目）"))
    assert_response :created, response.body
  end

  test "複製の日付が空のうちは確定できない（入力もれ）。日付を入れると確定できる" do
    sign_in_as users(:president)
    copy = json_after_duplicate(saved_application)
    save_version(copy["id"], kind: "confirm", base_version: 1, content: copy["content"])
    assert_response :unprocessable_entity
    assert_equal %w[start_at end_at submitted_on], json.dig("error", "details").map { |item| item["field"] }

    dated = copy["content"].merge("start_at" => "2028-10-07T10:00", "end_at" => "2028-10-08T16:30", "submitted_on" => "2028-09-25")
    save_version(copy["id"], kind: "confirm", base_version: 1, content: dated)
    assert_response :created, response.body
    assert_equal [ "2028-10-07", "2028-10-08" ], json["document"]["content"].values_at("schedule_day1_date", "schedule_day2_date")
  end

  test "日付を入れ直して1日の行事にすると、2日目の行は日程の外になる（日付が空のうちは言わない）" do
    sign_in_as users(:member)
    copy = json_after_duplicate(saved_application)
    one_day = copy["content"].merge("start_at" => "2028-10-07T10:00", "end_at" => "2028-10-07T16:30")
    save_version(copy["id"], kind: "save", base_version: 1, content: one_day)
    assert_response :unprocessable_entity
    assert_equal [ [ "schedule_day2", "out_of_range" ] ], json.dig("error", "details").map { |item| item.values_at("field", "code") }
  end

  test "確定ずみの書類も複製できる。複製は確定していない下書きで、元の確定はそのまま" do
    sign_in_as users(:member)
    confirmed = documents(:alpha_confirmed_application)
    api :post, "/api/v1/documents/#{confirmed.id}/duplicate"
    assert_response :created
    assert_equal [ "draft", "架空の確定ずみ行事" ], [ json["document"]["status"], json["document"]["content"]["event_name"] ]
    assert_not_nil confirmed.reload.confirmed_at
  end

  test "いまは選べない人（退部した人）は、複製で参加者から外れる。責任者が在籍中でなければ空になる" do
    sign_in_as users(:member)
    source = saved_application(application_content(participants: [ { student_id: "9900003" }, { student_id: "9900002" } ],
                                                    responsible_student_id: "9900002", responsible_name: "架空 二郎"))
    memberships(:vice_president_alpha).officers.destroy_all
    memberships(:vice_president_alpha).update!(withdrawn_at: Time.current)

    api :post, "/api/v1/documents/#{source}/duplicate"
    assert_response :created
    content = json["document"]["content"]
    assert_equal [ %w[9900003], 1 ], [ content["participants"].map { |row| row["student_id"] }, content["participant_count"] ]
    assert_equal [ nil, nil, nil ], content.values_at("responsible_student_id", "responsible_name", "responsible_phone")
    assert_includes json["document"]["missing"].map { |item| item["field"] }, "responsible_name"
  end

  test "古い版の定義ファイルの書類を複製すると、一番新しい版になる。自動保存の控えは写さない" do
    sign_in_as users(:president)
    camp = documents(:alpha_camp_application) # 版1は v1。member の控えがある
    api :post, "/api/v1/documents/#{camp.id}/duplicate"
    assert_response :created
    assert_equal [ "v3", nil, "架空の夏合宿", nil ], json["document"].values_at("template_set", "template_change").push(json["document"]["content"]["event_name"], json["document"]["autosave"])
    assert_equal "v3", Document.find(json["document"]["id"]).latest_version.template_set
  end

  test "行事の申請のほかは複製できない（422）。まだ保存していない書類も複製できない（409）" do
    sign_in_as users(:president)
    assert_no_difference -> { Document.count } do
      api :post, "/api/v1/documents/#{documents(:alpha_officer_report).id}/duplicate"
    end
    assert_equal [ 422, "not_duplicable" ], [ response.status, error_code ]

    api :post, "/api/v1/circles/#{circles(:alpha).id}/documents", kind: "event_report", event_id: events(:alpha_autumn).id
    api :post, "/api/v1/documents/#{json['document']['id']}/duplicate"
    assert_equal [ 422, "not_duplicable" ], [ response.status, error_code ]

    fresh = create_application["id"]
    assert_no_difference -> { Document.count } do
      api :post, "/api/v1/documents/#{fresh}/duplicate"
    end
    assert_equal [ 409, "not_saved" ], [ response.status, error_code ]

    sign_in_as users(:member)
    api :post, "/api/v1/documents/#{documents(:alpha_officer_report).id}/duplicate"
    assert_response :not_found
  end

  private

  def json_after_duplicate(source)
    api :post, "/api/v1/documents/#{source}/duplicate"
    assert_response :created, response.body
    json["document"]
  end
end
