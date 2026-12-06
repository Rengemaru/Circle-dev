require "test_helper"
require "support/document_api_helpers"

# 自動で入る値だけで、書類が保存・確定できる（TASK_22）。
# 学部・学科の対応表は本物のファイル（config/departments.yml）を使う。テストの利用者は学生番号が 99 で始まる。
class AutofillTest < ActionDispatch::IntegrationTest
  include DocumentApiHelpers

  KINDS = %w[clubhouse event_application new_member_registration officer_registration withdrawal_notice].freeze

  setup do
    Department.table = nil
    @alpha = circles(:alpha)
  end

  def create(kind, **params)
    api :post, "/api/v1/circles/#{@alpha.id}/documents", kind: kind, **params
    assert_response :created, response.body
    json["document"]
  end

  test "学生番号 99 の人が作った行事の申請は、自動で入った学部・学科を直さずに保存・確定できる" do
    sign_in_as users(:member)
    document = create("event_application")
    content = document["content"]
    assert_equal [ "架空開発", "架空テスト" ], content.values_at("responsible_faculty", "responsible_department"),
                 "書類には対応表の短い名前（「学部」「学科」を付けない）が入る"

    save_version(document["id"], kind: "save", base_version: 0, content: content)
    assert_response :created, response.body

    # 確定に要る入力欄を埋める（学内の参加願が出るように学内にする）。自動で入った人の欄（responsible_*）はそのまま
    filled = content.merge(application_content.stringify_keys.reject { |key, _| key.start_with?("responsible_") })
    assert_equal "学内", filled["campus"]
    save_version(document["id"], kind: "save", base_version: 1, content: filled)
    assert_response :created, response.body
    save_version(document["id"], kind: "confirm", base_version: 2)
    assert_response :created, response.body
    assert_equal "架空開発", json["document"]["content"]["responsible_faculty"]
  end

  test "ほかの種類も、作ったときの内容のまま保存できる（自動で入る値が様式の欄に入る）" do
    sign_in_as users(:president)
    KINDS.each do |kind|
      document = create(kind)
      save_version(document["id"], kind: "save", base_version: 0, content: document["content"])
      assert_response :created, "#{kind}: #{response.body}"
    end
  end

  test "画面で見せる学部・学科の名前は、これまでどおり「学部」「学科」付き" do
    sign_in_as users(:member)
    api :get, "/api/v1/departments/99"
    assert_equal({ "code" => "99", "faculty" => "架空開発学部", "department" => "架空テスト学科" }, json["department"])
  end

  test "自動で入る欄が入らないときは、422 の details に auto と値の出どころが付く" do
    # 入口の上限より前に入った長い団体名（開発の架空のデータだけで起こりうる）
    @alpha.update_column(:name, "架" * 30)
    sign_in_as users(:president)
    document = create("clubhouse")
    save_version(document["id"], kind: "save", base_version: 0, content: document["content"])
    assert_response :unprocessable_entity
    detail = json.dig("error", "details").find { |d| d["field"] == "circle_name" }
    assert_equal [ "too_long", true, "circle.name" ], detail.values_at("code", "auto", "source")
  end

  test "入力欄で入らないときは auto の印を付けない" do
    sign_in_as users(:member)
    document = create("event_application")
    save_version(document["id"], kind: "save", base_version: 0, content: document["content"].merge("campus" => "学内", "responsible_faculty" => "架" * 10))
    assert_response :unprocessable_entity
    detail = json.dig("error", "details").find { |d| d["field"] == "responsible_faculty" }
    assert_equal "too_long", detail["code"]
    assert_not detail.key?("auto")
  end

  # ---- 入口の上限（開発者の決定・2026-12-06） ---------------------------------

  test "登録とプロフィールで、氏名は17字まで・電話番号はハイフンで3つに区切った形" do
    sign_in_as users(:member)
    api :patch, "/api/v1/me", name: "架" * 18
    assert_response :unprocessable_entity
    assert_equal [ "name", "too_long" ], json.dig("error", "details", 0).values_at("field", "code")

    api :patch, "/api/v1/me", phone: "09012345678"
    assert_response :unprocessable_entity
    assert_equal [ "phone", "invalid" ], json.dig("error", "details", 0).values_at("field", "code")
    assert_includes json.dig("error", "details", 0, "message"), "ハイフンで3つに区切って"

    api :patch, "/api/v1/me", name: "架" * 17, phone: "084-936-2111"
    assert_response :ok
  end

  test "サークルを作る・直すとき、団体名は20字まで・部室番号は10字まで" do
    sign_in_as users(:super_admin)
    api :post, "/api/v1/admin/circles", name: "架" * 21, operator_name: "架空 操作者"
    assert_response :unprocessable_entity
    assert_includes json.dig("error", "details").map { |d| d["field"] }, "name"

    sign_in_as users(:president)
    api :patch, "/api/v1/circles/#{@alpha.id}", room_number: "1" * 11
    assert_response :unprocessable_entity
    assert_equal "room_number", json.dig("error", "details", 0, "field")
  end

  test "顧問を足す・直すとき、氏名17字・職名20字まで、電話番号はハイフンで3つに区切った形" do
    sign_in_as users(:president)
    api :post, "/api/v1/circles/#{@alpha.id}/advisors", name: "架" * 18, title: "職" * 21, phone: "000-0000"
    assert_response :unprocessable_entity
    assert_equal %w[name phone title], json.dig("error", "details").map { |d| d["field"] }.sort

    api :post, "/api/v1/circles/#{@alpha.id}/advisors", name: "架" * 17, title: "職" * 20, phone: "000-000-0000"
    assert_response :created
  end
end
