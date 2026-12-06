require "test_helper"

# 認証の設定（config/initializers/auth.rb の AuthConfig）。環境変数から読み、起動のときに確かめる。
class AuthConfigTest < ActiveSupport::TestCase
  PRODUCTION_ENV = {
    "AUTH_MODE" => "entra",
    "ENTRA_TENANT_ID" => "11111111-1111-1111-1111-111111111111",
    "ENTRA_CLIENT_ID" => "22222222-2222-2222-2222-222222222222",
    "ENTRA_CLIENT_SECRET" => "dummy-secret-for-test",
    "AUTH_ALLOWED_EMAIL_DOMAIN" => "example.ac.jp",
    "SUPER_ADMIN_EMAILS" => "kanri@example.ac.jp",
    "APP_ORIGINS" => "https://circle.example.ac.jp"
  }.freeze

  test "本番の設定がそろっていれば起動できる" do
    config = AuthConfig.from_env("production", PRODUCTION_ENV)
    assert_nothing_raised { config.validate! }
    assert_not config.dev_login_enabled?
  end

  test "本番で開発用のログイン口を有効にする設定（AUTH_MODE=dev）が入っていたら起動しない" do
    config = AuthConfig.from_env("production", PRODUCTION_ENV.merge("AUTH_MODE" => "dev"))
    error = assert_raises(AuthConfig::Invalid) { config.validate! }
    assert_match "AUTH_MODE", error.message
  end

  test "本番では AUTH_MODE を書かないと起動しない（既定で開発用にならない）" do
    config = AuthConfig.from_env("production", PRODUCTION_ENV.except("AUTH_MODE"))
    assert_raises(AuthConfig::Invalid) { config.validate! }
  end

  test "本番でテナント・アプリの番号・秘密の鍵・ドメイン・送り元のどれかが欠けたら起動しない" do
    %w[ENTRA_TENANT_ID ENTRA_CLIENT_ID ENTRA_CLIENT_SECRET AUTH_ALLOWED_EMAIL_DOMAIN APP_ORIGINS].each do |name|
      config = AuthConfig.from_env("production", PRODUCTION_ENV.except(name))
      error = assert_raises(AuthConfig::Invalid, "#{name} がなくても起動してしまう") { config.validate! }
      assert_match name, error.message
    end
  end

  test "知らない AUTH_MODE では起動しない" do
    config = AuthConfig.from_env("development", { "AUTH_MODE" => "password" })
    assert_raises(AuthConfig::Invalid) { config.validate! }
  end

  test "開発とテストは、何も書かなければ開発用のログイン口が有効" do
    assert AuthConfig.from_env("development", {}).dev_login_enabled?
    assert AuthConfig.from_env("test", {}).dev_login_enabled?
  end

  test "テストでは APP_ORIGINS の環境変数を読まず、テストの送り元だけを許す（compose の開発用の値が入っていても通る）" do
    config = AuthConfig.from_env("test", { "APP_ORIGINS" => "http://localhost:3000" })
    assert_equal [ "http://www.example.com" ], config.app_origins
    assert_equal [ "http://localhost:3000" ], AuthConfig.from_env("development", { "APP_ORIGINS" => "http://localhost:3000" }).app_origins
  end

  test "開発でも AUTH_MODE=entra にすると開発用のログイン口はなくなる" do
    config = AuthConfig.from_env("development", PRODUCTION_ENV)
    assert_not config.dev_login_enabled?
  end

  test "学生番号：記号1文字＋7桁のアドレスから取り出す" do
    config = AuthConfig.from_env("test", {})
    assert_equal "9912345", config.student_id_from("h9912345@example.com")
    assert_equal "9912345", config.student_id_from("H9912345@example.com")
  end

  test "学生番号：形が合わないアドレスからは取り出さない" do
    config = AuthConfig.from_env("test", {})
    [ "shokuin@example.com", "9912345@example.com", "hh9912345@example.com",
      "h991234@example.com", "h99123456@example.com", "h9912345x@example.com" ].each do |email|
      assert_nil config.student_id_from(email), "#{email} から学生番号を取り出してしまう"
    end
  end

  test "学生番号の決まりは設定（AUTH_STUDENT_ID_PATTERN）で変えられる" do
    config = AuthConfig.from_env("test", { "AUTH_STUDENT_ID_PATTERN" => '\A[a-z]{2}(?<student_id>[0-9]{7})\z' })
    assert_equal "9912345", config.student_id_from("ab9912345@example.com")
    assert_nil config.student_id_from("a9912345@example.com")
  end

  test "許すドメインのアドレスだけを通す（大文字小文字は区別しない）" do
    config = AuthConfig.from_env("production", PRODUCTION_ENV)
    assert config.email_allowed?("h9912345@example.ac.jp")
    assert config.email_allowed?("H9912345@EXAMPLE.AC.JP")
    assert_not config.email_allowed?("h9912345@example.com")
    assert_not config.email_allowed?("h9912345@sub.example.ac.jp")
    assert_not config.email_allowed?("h9912345@example.ac.jp.evil.example")
    assert_not config.email_allowed?("a@b@example.ac.jp")
    assert_not config.email_allowed?(nil)
  end

  test "全体の管理者は SUPER_ADMIN_EMAILS に書いたアドレスの人だけ。複数書ける" do
    config = AuthConfig.from_env("production", PRODUCTION_ENV.merge("SUPER_ADMIN_EMAILS" => " Kanri@example.ac.jp , kanri2@example.ac.jp "))
    assert config.super_admin?("kanri@example.ac.jp")
    assert config.super_admin?("kanri2@example.ac.jp")
    assert_not config.super_admin?("h9912345@example.ac.jp")
    assert_not config.super_admin?(nil)
  end
end
