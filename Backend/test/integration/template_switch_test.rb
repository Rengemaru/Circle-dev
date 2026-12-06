require "test_helper"
require "support/document_api_helpers"

# 下書きの途中で新しい版の定義ファイルが来たとき（書類のまとまりの設計 §2-6）。
# 確定していない書類は、開いたときに新しい版へ切り替わり、増えた欄となくなった欄が返る。確定ずみは作ったときの版のまま。
class TemplateSwitchTest < ActionDispatch::IntegrationTest
  include DocumentApiHelpers

  setup do
    Department.table = { "99" => { "faculty" => "架空学部", "department" => "架空学科", "faculty_short" => "架空", "department_short" => "架空" } }
    @alpha = circles(:alpha)
  end
  teardown { Department.table = nil }

  # 今の版（v3）から「主催」の欄を抜き、「古いメモ」の欄を足した、架空の古い版（v1 の代わり）
  def old_definition
    data = DocumentKind.find("event_application", "v3").data.deep_dup
    fields = data["sections"].first["fields"]
    fields.reject! { |field| field["key"] == "organizer" }
    fields << { "key" => "old_memo", "label" => "古いメモ", "type" => "text", "max_length" => 20 }
    data.merge("version" => 1)
  end

  # 古い版（v1）で保存した下書き
  def old_draft
    document = @alpha.documents.create!(kind: "event_application", created_by: users(:member), event: @alpha.events.create!)
    document.versions.create!(number: 1, kind: :save, template_set: "v1", author: users(:member), author_name: "架空 三子",
                              content: { "event_name" => "架空の古い様式の行事", "old_memo" => "古い欄の中身", "venue" => "架空キャンパス 1号館" })
    document
  end

  test "下書きを開くと新しい版に切り替わり、増えた欄となくなった欄が返る。保存すると新しい版の名前で版ができる" do
    with_document_kind("event_application", "v1", old_definition) do
      sign_in_as users(:member)
      document = old_draft

      assert_no_difference -> { DocumentVersion.count } do
        api :get, "/api/v1/documents/#{document.id}"
      end
      assert_response :ok
      opened = json["document"]
      assert_equal "v3", opened["template_set"]
      change = opened["template_change"]
      assert_equal [ "v1", "v3" ], change.values_at("from", "to")
      assert_equal [ { "section" => "行事の基本", "field" => "organizer", "label" => "主催" } ], change["added"]
      assert_equal [ { "section" => "行事の基本", "field" => "old_memo", "label" => "古いメモ" } ], change["removed"]
      # 同じ名前の項目は引き継ぎ、なくなった欄は内容から落ちる
      assert_equal [ "架空の古い様式の行事", "架空キャンパス 1号館", false ],
                   opened["content"].values_at("event_name", "venue").push(opened["content"].key?("old_memo"))
      assert opened["content"].key?("organizer")
      assert_equal "v1", document.reload.latest_version.template_set, "開いただけでは何も書かない"

      # 保存すると、新しい版の名前で版ができ、切り替えの知らせは出なくなる
      save_version(document.id, kind: "save", base_version: 1, content: opened["content"].merge("organizer" => "架空サークルA"))
      assert_response :created, response.body
      assert_equal [ "v3", nil, 2 ], json["document"].values_at("template_set", "template_change", "version")
      assert_equal %w[v1 v3], document.reload.versions.map(&:template_set)

      # なくなった欄の内容は、前の版に残っている。違いにも「消えた」として出る
      api :get, "/api/v1/documents/#{document.id}/versions/1"
      assert_equal [ "v1", "古い欄の中身" ], [ json["version"]["template_set"], json["version"]["content"]["old_memo"] ]
      api :get, "/api/v1/documents/#{document.id}/versions/2/diff"
      basic = json["diff"]["sections"].find { |section| section["title"] == "行事の基本" }["fields"]
      memo = basic.find { |entry| entry["field"] == "old_memo" }
      assert_equal [ "removed", [ { "status" => "removed", "text" => "古い欄の中身" } ] ], memo.values_at("status", "lines")
      assert_equal "added", basic.find { |entry| entry["field"] == "organizer" }["status"]
    end
  end

  test "欄が同じなら、増えた欄もなくなった欄も空で返る（様式だけが新しくなった）" do
    sign_in_as users(:president)
    camp = documents(:alpha_camp_application) # 版1は v1。今の一番新しい版は v3
    api :put, "/api/v1/documents/#{camp.id}/autosave", takeover: true
    api :get, "/api/v1/documents/#{camp.id}"
    assert_equal "v3", json["document"]["template_set"]
    assert_equal [ "v1", "v3", [], [] ], json["document"]["template_change"].values_at("from", "to", "added", "removed")
    assert_equal DocumentKind.find("event_application").data["note"], json["document"]["template_change"]["note"]
  end

  test "確定ずみの書類は、作ったときの版のまま。確定を取り消すと下書きに戻り、新しい版に切り替わる" do
    sign_in_as users(:president)
    report = documents(:alpha_officer_report) # v1 で確定。今の一番新しい版は v2
    api :get, "/api/v1/documents/#{report.id}"
    assert_equal [ "v1", nil ], json["document"].values_at("template_set", "template_change")

    api :post, "/api/v1/documents/#{report.id}/unconfirm"
    assert_response :ok
    assert_equal "v2", json["document"]["template_set"]
    assert_equal [ "v1", "v2" ], json["document"]["template_change"].values_at("from", "to")
    assert_equal "v1", report.reload.latest_version.template_set, "取り消しでできる版は、確定した版の写し"
  end

  test "確定は、切り替わった後の新しい版の様式で行う" do
    with_document_kind("event_application", "v1", old_definition) do
      sign_in_as users(:member)
      document = old_draft
      save_version(document.id, kind: "confirm", base_version: 1, content: application_content)
      assert_response :created, response.body
      assert_equal [ "confirmed", "v3", nil ], json["document"].values_at("status", "template_set", "template_change")
      assert_equal "v3", document.reload.latest_version.template_set
    end
  end
end
