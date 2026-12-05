require "test_helper"

# Microsoft（Entra ID）のログイン。本物の Microsoft は通さず、OmniAuth のまねた返事で確かめる。
class EntraLoginTest < ActionDispatch::IntegrationTest
  setup do
    OmniAuth.config.test_mode = true
  end

  teardown do
    OmniAuth.config.mock_auth[:entra_id] = nil
    OmniAuth.config.test_mode = false
  end

  def tenant
    Rails.application.config.x.auth.tenant_id
  end

  # Microsoft から返ってくる「誰か」の情報のまね。
  def mock_microsoft(oid:, email:, tid: tenant, name: "架空 新人")
    OmniAuth.config.mock_auth[:entra_id] = OmniAuth::AuthHash.new(
      provider: "entra_id",
      uid: "#{tid}#{oid}",
      info: { name: name, email: email },
      credentials: { token: "access-token-must-not-be-saved", expires: true },
      extra: { raw_info: { "oid" => oid, "tid" => tid, "preferred_username" => email, "email" => email, "name" => name } }
    )
  end

  def login_through_microsoft
    post "/api/v1/auth/login"
    assert_redirected_to "http://www.example.com/api/v1/auth/callback"
    follow_redirect!
  end

  test "GET /api/v1/auth/login は、合言葉入りの POST のフォームを返す（開始は POST だけ）" do
    get "/api/v1/auth/login"
    assert_response :ok
    assert_equal "text/html", response.media_type
    assert_match %r{<form[^>]+method="post"[^>]+action="/api/v1/auth/login"}, response.body
    assert_match 'name="authenticity_token"', response.body
  end

  test "許したテナントとドメインの人は入れる。戻った後は画面のトップへ送る" do
    mock_microsoft(oid: "entra-new-1", email: "h9912345@example.com")
    assert_difference("User.count", 1) { login_through_microsoft }
    assert_redirected_to "/"

    get "/api/v1/me"
    assert_response :ok
    assert_equal "9912345", json.dig("user", "student_id")
    assert_equal "entra-new-1", User.find(json.dig("user", "id")).entra_oid
  end

  test "アクセストークンはログイン状態に入れない" do
    mock_microsoft(oid: "entra-new-2", email: "h9912346@example.com")
    login_through_microsoft
    assert_equal %w[last_seen_at user_id], session.to_hash.keys.grep_v(/\A(_csrf_token|session_id)\z/).sort
    assert_no_match "access-token-must-not-be-saved", session.to_hash.to_s
  end

  test "?return_to= に自分のサイトのパスを付けて始めると、ログイン後にその画面へ戻る" do
    mock_microsoft(oid: "entra-return-1", email: "h9912351@example.com")
    get "/api/v1/auth/login", params: { return_to: "/circles/abc/documents?status=draft" }
    login_through_microsoft
    assert_redirected_to "/circles/abc/documents?status=draft"
  end

  test "?return_to= が外の住所・// で始まる・空なら、ログイン後は / に戻る" do
    [ "https://evil.example/", "//evil.example/x", "" ].each_with_index do |return_to, index|
      mock_microsoft(oid: "entra-return-bad-#{index}", email: "h99124#{60 + index}@example.com")
      get "/api/v1/auth/login", params: { return_to: return_to }
      login_through_microsoft
      assert_redirected_to "/", "#{return_to.inspect} のとき / に戻らない"
      delete "/api/v1/session", headers: { "Origin" => ORIGIN }
    end
  end

  test "戻り先は1回使ったら消える（次のログインには持ち越さない）" do
    mock_microsoft(oid: "entra-return-2", email: "h9912352@example.com")
    get "/api/v1/auth/login", params: { return_to: "/profile" }
    login_through_microsoft
    assert_redirected_to "/profile"
    assert_nil session[:return_to]
  end

  test "ログインに失敗したら、戻り先を付けてログイン画面へ戻す（やり直しても元の画面へ行ける）" do
    mock_microsoft(oid: "entra-return-3", email: "h9912353@gmail.example")
    get "/api/v1/auth/login", params: { return_to: "/circles/abc/home" }
    login_through_microsoft
    assert_redirected_to "/login?error=domain_not_allowed&return_to=%2Fcircles%2Fabc%2Fhome"
  end

  test "Microsoft 側で失敗したときも、戻り先を付けてログイン画面へ戻す" do
    OmniAuth.config.mock_auth[:entra_id] = :access_denied
    get "/api/v1/auth/login", params: { return_to: "/profile" }
    login_through_microsoft
    assert_redirected_to "/login?error=login_failed&return_to=%2Fprofile"
  end

  test "ログインに失敗したとき、戻り先が正しくなければ付けない" do
    mock_microsoft(oid: "entra-return-4", email: "h9912354@gmail.example")
    get "/api/v1/auth/login", params: { return_to: "https://evil.example/" }
    login_through_microsoft
    assert_redirected_to "/login?error=domain_not_allowed"
  end

  test "許していないドメインは入れない" do
    mock_microsoft(oid: "entra-new-3", email: "h9912347@gmail.example")
    assert_no_difference("User.count") { login_through_microsoft }
    assert_redirected_to "/login?error=domain_not_allowed"

    get "/api/v1/me"
    assert_response :unauthorized
  end

  test "許していないテナントは入れない" do
    mock_microsoft(oid: "entra-new-4", email: "h9912348@example.com", tid: "99999999-9999-9999-9999-999999999999")
    assert_no_difference("User.count") { login_through_microsoft }
    assert_redirected_to "/login?error=tenant_not_allowed"
  end

  test "Microsoft 側でログインが失敗したら、ログイン画面へ戻す" do
    OmniAuth.config.mock_auth[:entra_id] = :access_denied
    login_through_microsoft
    assert_redirected_to "/login?error=login_failed"
  end

  test "Microsoft のログイン画面では毎回アカウントを選ばせる" do
    options = Rails.application.config.x.auth.entra_options
    assert_equal "select_account", options[:authorize_params][:prompt]
    assert_equal "/api/v1/auth/login", options[:request_path]
    assert_equal "/api/v1/auth/callback", options[:callback_path]
    assert_equal tenant, options[:tenant_id]
  end

  test "開始のときに prompt を送っても、アカウントを選ぶ画面は省けない" do
    env = Rack::MockRequest.env_for("/api/v1/auth/login?prompt=none", method: "POST")
    Rails.application.config.x.auth.entra_options[:setup].call(env)
    assert_nil Rack::Request.new(env).params["prompt"]
  end
end
