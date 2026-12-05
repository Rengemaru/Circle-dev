require "test_helper"

# サークルの設定（GET・PATCH /circles/:circle_id）。
class CircleSettingsTest < ActionDispatch::IntegrationTest
  def alpha = circles(:alpha)

  test "部員はサークルの設定を見られる" do
    sign_in_as users(:member)
    get "/api/v1/circles/#{alpha.id}"
    assert_response :ok
    assert_equal({ "id" => alpha.id, "name" => "架空サークルA", "short_name" => "架空A", "room_number" => "A-101", "status" => "active" },
                 json["circle"])
  end

  test "ないサークルは 404（全体の管理者でも）。UUID でない住所も 404" do
    sign_in_as users(:super_admin)
    get "/api/v1/circles/#{SecureRandom.uuid}"
    assert_response :not_found
    assert_equal "not_found", error_code
    get "/api/v1/circles/1"
    assert_response :not_found
  end

  test "管理者は部室番号と略称を直せる。団体名と状態は変えられない" do
    sign_in_as users(:president)
    api :patch, "/api/v1/circles/#{alpha.id}", room_number: "B-303", short_name: "カクA", name: "乗っ取り", status: "inactive"
    assert_response :ok
    assert_equal "B-303", json.dig("circle", "room_number")
    assert_equal "カクA", json.dig("circle", "short_name")
    assert_equal "架空サークルA", alpha.reload.name
    assert alpha.active?
  end

  test "部室番号は空にできる（部室のないサークル）。略称は10文字まで（422）" do
    sign_in_as users(:president)
    api :patch, "/api/v1/circles/#{alpha.id}", room_number: ""
    assert_response :ok
    assert json.dig("circle", "room_number").blank?

    api :patch, "/api/v1/circles/#{alpha.id}", short_name: "あ" * 11
    assert_response :unprocessable_entity
    assert_equal "validation_failed", error_code
    assert_equal "short_name", json.dig("error", "details").first["field"]
  end
end
