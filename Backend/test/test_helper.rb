ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    # 認証の設定（AuthConfig）を、ブロックの間だけ差し替える。
    # 例：with_auth_config(super_admin_emails: [ "x@example.com" ]) { ... }
    def with_auth_config(**changes)
      original = Rails.application.config.x.auth
      Rails.application.config.x.auth = original.with(**changes)
      yield
    ensure
      Rails.application.config.x.auth = original
    end
  end
end

module ActionDispatch
  class IntegrationTest
    # テストの送り元。AuthConfig のテスト用の既定値（APP_ORIGINS）と同じ。
    ORIGIN = "http://www.example.com".freeze

    # 開発用のログイン口から、その利用者で入る。本物のログインと同じ処理を通る。
    def sign_in_as(user)
      post "/api/v1/auth/dev_login", params: { email: user.email }, headers: { "Origin" => ORIGIN }, as: :json
      assert_response :ok, "ログインできなかった: #{response.body}"
    end

    def json
      JSON.parse(response.body)
    end
  end
end
