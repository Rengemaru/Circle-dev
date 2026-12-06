require "test_helper"
require "support/document_api_helpers"

# 自動保存の控えの「元の版」と、控えを消す口（TASK_19）。値はすべて架空。
#
# 控えは、どの版から書き始めたか（base_version）を持つ。控えの元の版が最後の版と違うときは、
# その控えで保存・確定すると 409（version_conflict）。古い版から書いた控えで、後の版を黙って上書きしない。
class DocumentAutosaveBaseTest < ActionDispatch::IntegrationTest
  include DocumentApiHelpers

  setup do
    Department.table = { "99" => { "faculty" => "架空学部", "department" => "架空学科", "faculty_short" => "架空", "department_short" => "架空" } }
    sign_in_as users(:president)
    @id = saved_application # 版1
  end

  teardown { Department.table = nil }

  # 部員（member）が版1を開いたまま、部長（president）が版2を保存する。その後で member の画面が控えを置く
  def stale_autosave_by_member
    save_version(@id, kind: "save", base_version: 1, content: application_content(venue: "部長が直した会場"))
    assert_response :created
    sign_in_as users(:member)
    api :put, "/api/v1/documents/#{@id}/autosave", base_version: 1, content: application_content(venue: "版1から書いた会場")
    assert_response :ok, response.body
  end

  test "古い版から書いた控えで保存すると 409（version_conflict）。後の版は上書きされない" do
    stale_autosave_by_member
    assert_equal [ 1, true ], json["autosave"].values_at("base_version", "outdated")

    api :get, "/api/v1/documents/#{@id}"
    document = json["document"]
    assert_equal [ 2, "autosave" ], document.values_at("version", "content_source")
    assert_equal [ 1, true ], document["autosave"].values_at("base_version", "outdated")

    # 画面が「今の版（2）」を base_version にして送っても、控えの元の版が古ければ止める
    assert_no_difference -> { DocumentVersion.count } do
      save_version(@id, kind: "save", base_version: 2)
      assert_equal [ 409, "version_conflict" ], [ response.status, error_code ]
      assert_equal [ "autosave", "outdated", 1, 2 ], json["error"]["details"].first.values_at("field", "code", "base_version", "latest_version")

      save_version(@id, kind: "save", base_version: 2, content: application_content(venue: "版1から書いた会場"))
      assert_equal [ 409, "version_conflict" ], [ response.status, error_code ]
      save_version(@id, kind: "confirm", base_version: 2)
      assert_equal [ 409, "version_conflict" ], [ response.status, error_code ]
    end
    assert_equal "部長が直した会場", Documents::Snapshot.read(DocumentKind.find("event_application"), Document.find(@id).latest_version)["venue"]
  end

  test "最後の版から書き直して控えを置き直すと、保存できる" do
    stale_autosave_by_member
    api :put, "/api/v1/documents/#{@id}/autosave", base_version: 2, content: application_content(venue: "版2から書いた会場")
    assert_equal [ 2, false ], json["autosave"].values_at("base_version", "outdated")
    save_version(@id, kind: "save", base_version: 2)
    assert_response :created
    assert_equal [ 3, "版2から書いた会場" ], [ json["document"]["version"], json["document"]["content"]["venue"] ]
  end

  test "自分の控えを消すと、最後の版の内容に戻り、保存できる" do
    stale_autosave_by_member
    assert_no_difference -> { DocumentVersion.count } do
      api :delete, "/api/v1/documents/#{@id}/autosave"
    end
    assert_response :ok
    document = json["document"]
    assert_equal [ 2, "version", nil, "部長が直した会場" ], document.values_at("version", "content_source", "autosave").push(document["content"]["venue"])
    assert_equal [ nil, nil, nil, nil ], Document.find(@id).attributes.values_at("autosave", "autosave_author_id", "autosave_at", "autosave_base_version")

    save_version(@id, kind: "save", base_version: 2, content: application_content(venue: "消してから直した会場"))
    assert_response :created
  end

  test "控えがなければ、消しても何も起きない（200）" do
    api :delete, "/api/v1/documents/#{@id}/autosave"
    assert_response :ok
    assert_nil json["document"]["autosave"]
  end

  test "ほかの人の控えは消せない（409）。引き継いでから消す" do
    stale_autosave_by_member
    sign_in_as users(:president)
    api :delete, "/api/v1/documents/#{@id}/autosave"
    assert_equal [ 409, "autosave_conflict" ], [ response.status, error_code ]
    assert Document.find(@id).autosave.present?

    api :put, "/api/v1/documents/#{@id}/autosave", takeover: true
    assert_equal [ 1, true ], json["autosave"].values_at("base_version", "outdated"), "引き継いでも、元の版はそのまま"
    api :delete, "/api/v1/documents/#{@id}/autosave"
    assert_response :ok
    assert_nil Document.find(@id).autosave
  end

  test "控えを置くとき、content を送るなら base_version が要る。最後の版より新しい番号は 422" do
    api :put, "/api/v1/documents/#{@id}/autosave", content: { event_name: "書きかけ" }
    assert_equal [ 422, "base_version" ], [ response.status, json["error"]["details"].first["field"] ]
    api :put, "/api/v1/documents/#{@id}/autosave", base_version: "一", content: { event_name: "書きかけ" }
    assert_response :unprocessable_entity
    api :put, "/api/v1/documents/#{@id}/autosave", base_version: 2, content: { event_name: "書きかけ" }
    assert_equal [ 422, "base_version" ], [ response.status, json["error"]["details"].first["field"] ]
    assert_nil Document.find(@id).autosave
  end

  test "保存・確定・版に戻すと、控えと一緒に元の版も消える" do
    api :put, "/api/v1/documents/#{@id}/autosave", base_version: 1, content: application_content(venue: "書きかけ")
    save_version(@id, kind: "save", base_version: 1)
    assert_response :created
    assert_nil Document.find(@id).autosave_base_version

    api :put, "/api/v1/documents/#{@id}/autosave", base_version: 2, content: application_content(venue: "また書きかけ")
    api :post, "/api/v1/documents/#{@id}/versions/1/revert"
    assert_response :ok
    assert_nil Document.find(@id).autosave_base_version
  end

  test "まだ版のない書類の控えは、版0から書いたもの" do
    id = create_application["id"]
    api :put, "/api/v1/documents/#{id}/autosave", base_version: 0, content: application_content
    assert_equal [ 0, false ], json["autosave"].values_at("base_version", "outdated")
    save_version(id, kind: "save", base_version: 0)
    assert_response :created
  end
end
