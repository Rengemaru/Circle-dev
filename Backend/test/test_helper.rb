ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "pdf/reader"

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

    # API を呼ぶ。書き込みには送り元（Origin）が要るので、いつも付ける。
    # 例：api :post, "/api/v1/circles/#{id}/blocks", user_id: user.id
    def api(method, path, params = nil)
      if method == :get
        get path, params: params
      else
        send(method, path, params: params, headers: { "Origin" => ORIGIN }, as: :json)
      end
    end

    def error_code
      json.dig("error", "code")
    end

    def error_detail_codes
      json.dig("error", "details").map { |detail| detail["code"] }
    end
  end
end

# PDF から文字と位置を読み出して確かめる道具（テスト設計 §3-4。画像どうしの見比べはしない）
module PdfTestHelpers
  Run = Data.define(:text, :x, :y, :size)

  def pdf_pages(bytes) = PDF::Reader.new(StringIO.new(bytes)).pages

  # page.runs はページの中身を毎回読み直して重いので、同じページは1回だけ読む（TASK_20）
  def text_runs(page)
    @text_runs ||= {}.compare_by_identity
    @text_runs[page] ||= page.runs.map { |run| Run.new(text: run.text.delete("\u200B"), x: run.x, y: run.y, size: run.font_size) }.freeze
  end

  # 配置の枠（左上が x, y）の中で始まる文字を、上の行から順につないで返す（空白は除く）
  def text_in_box(page, placement, tolerance: 1.0)
    left = placement["x"] - tolerance
    right = placement["x"] + placement["width"] + tolerance
    top = placement["y"] + tolerance
    bottom = placement["y"] - placement.fetch("height", 0) - tolerance
    runs_in_box(page, left, right, top, bottom).map(&:text).join.gsub(/\s/, "")
  end

  def runs_in_box(page, left, right, top, bottom)
    text_runs(page).select { |run| run.x.between?(left, right) && run.y.between?(bottom, top) }
                   .sort_by { |run| [ -run.y.round(1), run.x ] }
  end

  # ページに描いた四角（x, y, 幅, 高さ）の一覧
  def rectangles(page)
    page.raw_content.scan(/(-?[\d.]+) (-?[\d.]+) (-?[\d.]+) (-?[\d.]+) re/).map { |nums| nums.map(&:to_f) }
  end

  # ページに引いた線分（[x1, y1, x2, y2]）の一覧（m のすぐ後に l が続くもの）
  def line_segments(page)
    page.raw_content.scan(/(-?[\d.]+) (-?[\d.]+) m\s+(-?[\d.]+) (-?[\d.]+) l/).map { |nums| nums.map(&:to_f) }
  end
end
