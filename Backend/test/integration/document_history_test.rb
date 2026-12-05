require "test_helper"
require "support/document_api_helpers"

# 版の違い（diff）と、版に戻す（revert）。
class DocumentHistoryTest < ActionDispatch::IntegrationTest
  include DocumentApiHelpers

  setup { Department.table = { "99" => { "faculty" => "架空学部", "department" => "架空学科" } } }
  teardown { Department.table = nil }

  def changed_content
    application_content(
      venue: "架空キャンパス 3号館", purpose: "部員どうしの交流のため\n新入部員の歓迎もかねる",
      participants: [ { student_id: "9900003" }, { student_id: "9900001" }, { student_id: "9900002" } ],
      schedule_day1: [ { time: "10:00", plan: "集合" }, { time: "12:00", plan: "昼食" } ],
      budget_transport_amount: 3500, lodging: ""
    )
  end

  # 版1 → 版2 を作る。返すのは書類の ID
  def two_versions
    id = saved_application
    save_version(id, kind: "save", base_version: 1, content: changed_content, message: "場所を変えた")
    assert_response :created, response.body
    id
  end

  def field(diff, name) = diff["sections"].flat_map { |section| section["fields"] }.find { |entry| entry["field"] == name }

  def lines(diff, name) = field(diff, name)["lines"].map { |line| line.values_at("status", "text") }

  # ---- 版の違い ----

  test "版の違い：内容を全部並べ、行ごとに「そのまま／増えた／消えた」を付ける。違いは保存しない" do
    sign_in_as users(:member)
    id = two_versions

    assert_no_difference -> { DocumentVersion.count } do
      api :get, "/api/v1/documents/#{id}/versions/2/diff"
    end
    assert_response :ok
    diff = json["diff"]
    assert_equal [ 1, 2, "場所を変えた" ], [ diff["from"]["number"], diff["to"]["number"], diff["to"]["message"] ]

    # 全部の項目が、定義ファイルの順に並ぶ
    assert_equal "自動で入る項目", diff["sections"].first["title"]
    assert_equal %w[行事の基本 いつ・どこで 宿泊 使用責任者 参加者 行動予定 お金], diff["sections"].map { |section| section["title"] }[1, 7]
    assert_equal [ "same", [ [ "same", "架空の秋の交流会" ] ] ], [ field(diff, "event_name")["status"], lines(diff, "event_name") ]
    assert_equal "行事名", field(diff, "event_name")["label"]
    assert_equal [ "same", [] ], [ field(diff, "organizer")["status"], lines(diff, "organizer") ], "空のままの項目も並ぶ"

    # 値が1つの項目：前の行が消えて、新しい行が増える
    assert_equal "changed", field(diff, "venue")["status"]
    assert_equal [ [ "removed", "架空キャンパス 1号館" ], [ "added", "架空キャンパス 3号館" ] ], lines(diff, "venue")
    assert_equal [ "removed", [ [ "removed", "架空の宿" ] ] ], [ field(diff, "lodging")["status"], lines(diff, "lodging") ]

    # 文章は改行ごと、名簿は1人1行、予定表は1つの予定が1行、お金は費目ごとに1行
    assert_equal [ [ "same", "部員どうしの交流のため" ], [ "added", "新入部員の歓迎もかねる" ] ], lines(diff, "purpose")
    assert_equal [ [ "same", "9900001　架空 一郎" ], [ "added", "9900002　架空 二郎" ], [ "same", "9900003　架空 三子" ] ], lines(diff, "participants")
    assert_equal [ [ "same", "1日目　10:00　集合" ], [ "added", "1日目　12:00　昼食" ], [ "same", "2日目　16:30　解散" ] ], lines(diff, "schedule")
    assert_equal [ [ "removed", "交通費：3,000円　電車　部費" ], [ "added", "交通費：3,500円　電車　部費" ], [ "same", "その他：1,200円" ],
                   [ "same", "収入：200円" ], [ "removed", "合計：4,000円" ], [ "added", "合計：4,500円" ] ], lines(diff, "budget")

    # 自動で入る項目と計算も並ぶ
    assert_equal [ "団体名", [ [ "same", "架空サークルA" ] ] ], [ field(diff, "circle_name")["label"], lines(diff, "circle_name") ]
    assert_equal [ "参加者の人数", [ [ "removed", "2" ], [ "added", "3" ] ] ], [ field(diff, "participant_count")["label"], lines(diff, "participant_count") ]
    assert_equal [ [ "same", "2日間" ] ], lines(diff, "facility_duration")
    assert_equal diff["sections"].sum { |section| section["fields"].count { |entry| entry["status"] != "same" } }, diff["changed"]
  end

  test "版の違い：最初の版は、何もない所からの違い（全部が「増えた」）。from で比べる元を選べる" do
    sign_in_as users(:member)
    id = two_versions

    api :get, "/api/v1/documents/#{id}/versions/1/diff"
    assert_response :ok
    assert_nil json["diff"]["from"]
    statuses = json["diff"]["sections"].flat_map { |section| section["fields"] }.flat_map { |entry| entry["lines"].map { |line| line["status"] } }.uniq
    assert_equal [ "added" ], statuses
    assert_equal "added", field(json["diff"], "venue")["status"]

    api :get, "/api/v1/documents/#{id}/versions/2/diff", from: 0
    assert_nil json["diff"]["from"]

    # 逆向き（版2から見た版1）
    api :get, "/api/v1/documents/#{id}/versions/1/diff", from: 2
    assert_equal [ [ "removed", "架空キャンパス 3号館" ], [ "added", "架空キャンパス 1号館" ] ], lines(json["diff"], "venue")

    api :get, "/api/v1/documents/#{id}/versions/2/diff", from: 9
    assert_response :not_found
    api :get, "/api/v1/documents/#{id}/versions/9/diff"
    assert_response :not_found
    api :get, "/api/v1/documents/#{id}/versions/2/diff", from: "abc"
    assert_response :unprocessable_entity
  end

  test "版の違い：「匿名」になった人は、違いの表示でも「匿名」。管理者だけの種類は一般の部員に 404" do
    sign_in_as users(:member)
    id = two_versions
    VersionPerson.where(document_version_id: Document.find(id).versions.map(&:id), student_id: "9900001")
                 .update_all(anonymized: true, name: nil, student_id: nil)
    api :get, "/api/v1/documents/#{id}/versions/2/diff"
    assert_includes lines(json["diff"], "participants"), [ "same", "匿名" ]
    assert_not_includes response.body, "架空 一郎"

    api :get, "/api/v1/documents/#{documents(:alpha_officer_report).id}/versions/1/diff"
    assert_response :not_found
    sign_in_as users(:president)
    api :get, "/api/v1/documents/#{documents(:alpha_officer_report).id}/versions/1/diff"
    assert_response :ok
  end
end
