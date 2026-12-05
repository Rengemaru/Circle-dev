require "test_helper"

# 開発とテスト用のログイン口（POST /api/v1/auth/dev_login）。
class DevLoginTest < ActionDispatch::IntegrationTest
  test "架空の利用者のアドレスで入ると、その人として扱われる" do
    sign_in_as users(:president)
    assert_equal users(:president).id, json.dig("user", "id")
    assert_match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/, session[:user_id], "ログイン状態に入る利用者の番号は UUID")
    assert_equal users(:president).id, session[:user_id]

    get "/api/v1/me"
    assert_response :ok
    assert_equal "x9900001@example.com", json.dig("user", "email")
  end

  test "初めてのアドレスでも、本物と同じ処理で利用者ができ、学生番号が入る" do
    assert_difference("User.count", 1) do
      post "/api/v1/auth/dev_login", params: { email: "h9912345@example.com" }, headers: { "Origin" => ORIGIN }, as: :json
    end
    assert_response :ok
    assert_equal "9912345", json.dig("user", "student_id")
    assert_equal false, json.dig("user", "registered")
  end

  test "許していないドメインは、開発用の口でも入れない" do
    post "/api/v1/auth/dev_login", params: { email: "h9912345@gmail.example" }, headers: { "Origin" => ORIGIN }, as: :json
    assert_response :forbidden
    assert_equal "domain_not_allowed", json.dig("error", "code")

    get "/api/v1/me"
    assert_response :unauthorized
  end

  test "return_to を送ると、本物と同じ決まりで確かめた戻り先を返す（画面はそこへ進む）" do
    post "/api/v1/auth/dev_login", params: { email: users(:member).email, return_to: "/circles/abc/home" },
                                   headers: { "Origin" => ORIGIN }, as: :json
    assert_equal "/circles/abc/home", json["return_to"]

    post "/api/v1/auth/dev_login", params: { email: users(:member).email, return_to: "//evil.example" },
                                   headers: { "Origin" => ORIGIN }, as: :json
    assert_equal "/", json["return_to"]

    post "/api/v1/auth/dev_login", params: { email: users(:member).email }, headers: { "Origin" => ORIGIN }, as: :json
    assert_equal "/", json["return_to"]
  end

  test "アドレスがないと 422" do
    post "/api/v1/auth/dev_login", params: {}, headers: { "Origin" => ORIGIN }, as: :json
    assert_response :unprocessable_entity
    assert_equal "invalid_params", json.dig("error", "code")
  end

  test "送り元がほかのサイトなら入れない" do
    post "/api/v1/auth/dev_login", params: { email: users(:president).email }, headers: { "Origin" => "https://evil.example" }, as: :json
    assert_response :forbidden
    assert_equal "origin_not_allowed", json.dig("error", "code")
  end

  test "本番の設定（開発用の口が無効）では、経路そのものがない（404）" do
    with_auth_config(rails_env: "production", mode: "entra") do
      Rails.application.reload_routes!
      post "/api/v1/auth/dev_login", params: { email: users(:president).email }, headers: { "Origin" => ORIGIN }, as: :json
      assert_response :not_found
    end
  ensure
    Rails.application.reload_routes!
  end

  test "開発用の利用者の一覧：ログインの前に読めて、全体の管理者が先頭。電話番号は返さない" do
    get "/api/v1/auth/dev_users"
    assert_response :ok
    rows = json["users"]
    assert_equal users(:super_admin).email, rows.first["email"]
    assert rows.first["super_admin"]
    president = rows.find { |row| row["email"] == users(:president).email }
    assert_equal [ { "id" => circles(:alpha).id, "name" => circles(:alpha).name, "roles" => [ "president" ] } ], president["circles"]
    assert rows.find { |row| row["email"] == users(:suspended).email }["suspended"]
    assert_not_includes response.body, users(:president).phone
  end

  test "本番の設定では、開発用の利用者の一覧も経路そのものがない（404）" do
    with_auth_config(rails_env: "production", mode: "entra") do
      Rails.application.reload_routes!
      get "/api/v1/auth/dev_users"
      assert_response :not_found
    end
  ensure
    Rails.application.reload_routes!
  end
end
