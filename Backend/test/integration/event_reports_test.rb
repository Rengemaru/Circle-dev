require "test_helper"
require "support/document_api_helpers"

# 報告書・会計報告を、申請が確定した行事から作る。
class EventReportsTest < ActionDispatch::IntegrationTest
  include DocumentApiHelpers

  setup do
    Department.table = { "99" => { "faculty" => "架空学部", "department" => "架空学科", "faculty_short" => "架空", "department_short" => "架空" } }
    @alpha = circles(:alpha)
    @autumn = events(:alpha_autumn) # 申請が確定ずみ、報告書はまだ
    @camp = events(:alpha_camp)     # 申請は下書きのまま
  end
  teardown { Department.table = nil }

  def create_report(event_id) = api(:post, "/api/v1/circles/#{@alpha.id}/documents", { kind: "event_report", event_id: event_id }.compact)

  test "行事の一覧：reportable=true は、申請が確定ずみで報告がまだの行事だけ" do
    sign_in_as users(:member)
    api :get, "/api/v1/circles/#{@alpha.id}/events"
    assert_response :ok
    assert_equal [ 2, [ @autumn.id, @camp.id ] ], [ json["total"], json["events"].map { |row| row["id"] } ], "開始が新しい順"
    autumn, camp = json["events"]
    assert_equal [ "架空の確定ずみ行事", true, nil ], autumn.values_at("name", "reportable", "report")
    assert_equal [ documents(:alpha_confirmed_application).id, "event_application", "confirmed" ], autumn["application"].values_at("id", "kind", "status")
    assert_equal [ false, "draft" ], [ camp["reportable"], camp["application"]["status"] ]

    api :get, "/api/v1/circles/#{@alpha.id}/events", reportable: true
    assert_equal [ @autumn.id ], json["events"].map { |row| row["id"] }

    sign_in_as users(:other_circle_member)
    api :get, "/api/v1/circles/#{@alpha.id}/events", reportable: true
    assert_response :not_found
  end

  test "報告書は、申請が確定している行事からだけ作れる（ほかは 422 で、何もできない）" do
    sign_in_as users(:member)
    other = Event.create!(circle: circles(:beta), name: "ほかのサークルの行事")
    assert_no_difference -> { Document.count } do
      create_report(nil)
      assert_equal [ 422, [ "blank" ] ], [ response.status, error_detail_codes ]
      create_report("no-such-event")
      assert_equal [ 422, [ "inclusion" ] ], [ response.status, error_detail_codes ]
      create_report(other.id)
      assert_equal [ 422, [ "inclusion" ] ], [ response.status, error_detail_codes ], "ほかのサークルの行事は、ないのと同じ"
      create_report(@camp.id)
      assert_equal [ 422, [ "not_confirmed" ] ], [ response.status, error_detail_codes ]
    end
  end

  test "行事から報告書を作ると、申請のときの内容が初期値に入る。既に報告書があれば、それを返す" do
    sign_in_as users(:member)
    assert_difference -> { Document.count } => 1, -> { Event.count } => 0 do
      create_report(@autumn.id)
    end
    assert_response :created
    report = json["document"]
    assert_equal [ @autumn.id, "event_report", "draft", 0, "initial" ], report.values_at("event_id", "kind", "status", "version", "content_source")
    content = report["content"]
    assert_equal [ "架空の確定ずみ行事", "2026-11-01T10:00", "2026-11-01T15:00", "架空キャンパス 2号館", 12 ],
                 content.values_at("event_name", "start_at", "end_at", "venue", "participant_count")
    assert_equal [ 3000, "電車", nil, 500, 2500 ],
                 content.values_at("settlement_transport_amount", "settlement_transport_detail", "settlement_lodging_amount", "settlement_income_amount", "settlement_total")
    assert_equal [ "架空サークルA", Documents::Sources.today.iso8601 ], content.values_at("circle_name", "report_submitted_on")
    assert_equal %w[report_result], report["missing"].map { |item| item["field"] }

    # もう一度作ろうとすると、同じ報告書が返る（続きから書ける）
    assert_no_difference -> { Document.count } do
      create_report(@autumn.id)
    end
    assert_response :ok
    assert_equal report["id"], json["document"]["id"]

    # 報告書ができたので、報告を作れる行事の一覧から消える
    api :get, "/api/v1/circles/#{@alpha.id}/events", reportable: true
    assert_equal [], json["events"]
    api :get, "/api/v1/circles/#{@alpha.id}/events"
    assert_equal [ report["id"], "draft" ], json["events"].first["report"].values_at("id", "status")

    # 実際と違った所だけ直して保存・確定できる。保存した後は、申請の値で上書きされない
    save_version(report["id"], kind: "save", base_version: 0,
                               content: content.merge("participant_count" => 10, "settlement_transport_amount" => 2800, "report_result" => "予定どおり実施した。"))
    assert_response :created, response.body
    save_version(report["id"], kind: "confirm", base_version: 1)
    assert_response :created, response.body
    assert_equal [ 10, 2800, 2300, "架空キャンパス 2号館" ],
                 json["document"]["content"].values_at("participant_count", "settlement_transport_amount", "settlement_total", "venue")
    api :get, "/api/v1/documents/#{report['id']}/pdf"
    assert_response :ok
  end

  test "申請の確定を取り消しても、報告書はそのまま残る（開発者の決定）。取り消している間、新しい報告書は作れない" do
    sign_in_as users(:president)
    create_report(@autumn.id)
    report_id = json["document"]["id"]

    assert_no_difference -> { Document.count } do
      api :post, "/api/v1/documents/#{documents(:alpha_confirmed_application).id}/unconfirm"
    end
    assert_response :ok

    # まだ保存していない報告書でも、最後に確定した申請の値が初期値に入ったまま
    api :get, "/api/v1/documents/#{report_id}"
    assert_response :ok
    assert_equal [ @autumn.id, "架空の確定ずみ行事", 12 ], [ json["document"]["event_id"] ] + json["document"]["content"].values_at("event_name", "participant_count")
    save_version(report_id, kind: "save", base_version: 0, content: json["document"]["content"].merge("report_result" => "書きかけ"))
    assert_response :created, response.body

    # 報告書を消すと、申請を確定し直すまで、その行事からは作れない
    api :delete, "/api/v1/documents/#{report_id}"
    assert_response :no_content
    create_report(@autumn.id)
    assert_equal [ 422, [ "not_confirmed" ] ], [ response.status, error_detail_codes ]
    assert Event.exists?(@autumn.id), "報告書を消しても行事は残る"
  end

  test "event_id は、報告書のほかの種類では使わない（行事の申請は、いつも新しい行事を作る）" do
    sign_in_as users(:member)
    api :post, "/api/v1/circles/#{@alpha.id}/documents", kind: "event_application", event_id: @autumn.id
    assert_response :created
    assert_not_equal @autumn.id, json["document"]["event_id"]
  end
end
