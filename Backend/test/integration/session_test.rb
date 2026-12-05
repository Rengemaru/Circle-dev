require "test_helper"

# ログイン状態と、全部の API に共通の確かめ（401・403・送り元）。
class SessionTest < ActionDispatch::IntegrationTest
  test "ログインしていなければ 401（決まった形のエラー）" do
    get "/api/v1/me"
    assert_response :unauthorized
    assert_equal "unauthorized", json.dig("error", "code")
    assert json.dig("error", "message").present?
    assert_equal [], json.dig("error", "details")

    post "/api/v1/me", params: { name: "架空" }, headers: { "Origin" => ORIGIN }, as: :json
    assert_response :unauthorized

    delete "/api/v1/session", headers: { "Origin" => ORIGIN }
    assert_response :unauthorized
  end

  test "ログイン状態の Cookie は HttpOnly と SameSite=Lax" do
    sign_in_as users(:member)
    cookie = Array(response.headers["Set-Cookie"]).join("\n")
    assert_match(/_circle_session=/, cookie)
    assert_match(/httponly/i, cookie)
    assert_match(/samesite=lax/i, cookie)
  end

  test "最後に使ってから14日たつと切れる（401）" do
    sign_in_as users(:member)
    travel 14.days + 1.minute do
      get "/api/v1/me"
      assert_response :unauthorized
    end
  end

  test "13日目に使うと延び、そこから14日以内なら入ったまま" do
    sign_in_as users(:member)
    travel 13.days do
      get "/api/v1/me"
      assert_response :ok
    end
    travel 26.days do
      get "/api/v1/me"
      assert_response :ok
    end
    travel 40.days + 1.minute do
      get "/api/v1/me"
      assert_response :unauthorized
    end
  end

  test "ログアウトすると、次から 401" do
    sign_in_as users(:member)
    delete "/api/v1/session", headers: { "Origin" => ORIGIN }
    assert_response :no_content

    get "/api/v1/me"
    assert_response :unauthorized
  end

  test "書き込みは、送り元がないか、ほかのサイトなら 403" do
    sign_in_as users(:member)

    delete "/api/v1/session"
    assert_response :forbidden
    assert_equal "origin_not_allowed", json.dig("error", "code")

    delete "/api/v1/session", headers: { "Origin" => "https://evil.example" }
    assert_response :forbidden

    get "/api/v1/me"
    assert_response :ok, "読み出しは送り元を確かめない"
  end

  test "停止中の人：/me を見るのとログアウトはできる。ほかは 403" do
    sign_in_as users(:suspended)

    get "/api/v1/me"
    assert_response :ok
    assert_equal true, json.dig("user", "suspended")

    post "/api/v1/me", params: { name: "架空" }, headers: { "Origin" => ORIGIN }, as: :json
    assert_response :forbidden
    assert_equal "suspended", json.dig("error", "code")

    delete "/api/v1/session", headers: { "Origin" => ORIGIN }
    assert_response :no_content
  end

  test "ログインの後に停止されたら、Cookie が残っていても次の操作から 403（毎回 DB で確かめる）" do
    user = users(:unaffiliated)
    user.update!(name: nil, keep_after_graduation: nil)
    sign_in_as user
    user.update!(suspended_at: Time.current)

    post "/api/v1/me", params: { name: "架空", keep_after_graduation: true }, headers: { "Origin" => ORIGIN }, as: :json
    assert_response :forbidden
  end

  test "利用者が消えたら、Cookie が残っていても 401" do
    user = users(:unaffiliated)
    sign_in_as user
    user.memberships.delete_all
    user.join_requests.delete_all
    user.circle_blocks.delete_all
    user.delete

    get "/api/v1/me"
    assert_response :unauthorized
  end
end
