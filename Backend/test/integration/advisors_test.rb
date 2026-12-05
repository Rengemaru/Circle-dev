require "test_helper"

# 顧問（一覧、足す、直す、外す）。
class AdvisorsTest < ActionDispatch::IntegrationTest
  def alpha = circles(:alpha)

  test "部員は顧問の一覧を見られる。一般の部員には電話番号を返さない" do
    sign_in_as users(:member)
    get "/api/v1/circles/#{alpha.id}/advisors"
    assert_response :ok
    assert_equal [ "架空 顧問" ], json["advisors"].map { |advisor| advisor["name"] }
    assert_equal "教授", json["advisors"].first["title"]
    assert_not json["advisors"].first.key?("phone")
    assert_no_match(/000-0000/, response.body)
  end

  test "管理者と全体の管理者には、顧問の電話番号も返す（直す画面で使う）" do
    %i[president super_admin].each do |person|
      sign_in_as users(person)
      get "/api/v1/circles/#{alpha.id}/advisors"
      assert_equal "000-0000-0100", json["advisors"].first["phone"], person
    end
  end

  test "顧問を足せる。並び順は最後になる" do
    sign_in_as users(:president)
    assert_difference("alpha.advisors.count", 1) do
      api :post, "/api/v1/circles/#{alpha.id}/advisors", name: "架空 副顧問", title: "講師", phone: "000-0000-0200"
    end
    assert_response :created
    assert_equal "架空 副顧問", json.dig("advisor", "name")
    assert_equal 2, json.dig("advisor", "position")
  end

  test "顧問の氏名は空にできない（422）" do
    sign_in_as users(:president)
    api :post, "/api/v1/circles/#{alpha.id}/advisors", title: "講師"
    assert_response :unprocessable_entity
    assert_equal "name", json.dig("error", "details").first["field"]

    api :patch, "/api/v1/advisors/#{advisors(:alpha_advisor).id}", name: ""
    assert_response :unprocessable_entity
    assert_equal "架空 顧問", advisors(:alpha_advisor).reload.name
  end

  test "顧問を直せる、外せる" do
    advisor = advisors(:alpha_advisor)
    sign_in_as users(:president)
    api :patch, "/api/v1/advisors/#{advisor.id}", title: "准教授", circle_id: circles(:beta).id
    assert_response :ok
    assert_equal "准教授", advisor.reload.title
    assert_equal alpha, advisor.circle, "サークルは付け替えられない"

    assert_difference("Advisor.count", -1) { api :delete, "/api/v1/advisors/#{advisor.id}" }
    assert_response :no_content
  end

  test "ほかのサークルの顧問は直せない、外せない（404）" do
    advisor = Advisor.create!(circle: circles(:beta), name: "架空 他顧問", position: 1)
    sign_in_as users(:president)
    api :patch, "/api/v1/advisors/#{advisor.id}", name: "書き換え"
    assert_response :not_found
    api :delete, "/api/v1/advisors/#{advisor.id}"
    assert_response :not_found
    assert_equal "架空 他顧問", advisor.reload.name
  end
end
