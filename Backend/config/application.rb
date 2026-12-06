require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module CircleApi
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # 書類の PDF に埋め込むフォント（TrueType）。今は仮の IPAex明朝（Debian の fonts-ipaexfont-mincho）。
    # 本番のフォントに替えるときは、ここ（と Dockerfile・Dockerfile.dev・CI で入れるパッケージ）だけを直す。
    config.x.form_pdf_font = ENV.fetch("FORM_PDF_FONT", "/usr/share/fonts/opentype/ipaexfont-mincho/ipaexm.ttf")

    # 定期の処理（DailyCleanupJob）を「一覧だけ」で動かすか。CLEANUP_DRY_RUN=1 で一覧だけ、0 で本当に消す。
    # 既定は、開発では一覧だけ（手元の DB の架空のデータが年月で消えないように。開発者の決定・TASK_24）、ほかの環境では本当に消す。
    config.x.cleanup_dry_run = ENV.fetch("CLEANUP_DRY_RUN", Rails.env.development? ? "1" : "0") == "1"

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Only loads a smaller set of middleware suitable for API only apps.
    # Middleware like session, flash, cookies can be added back manually.
    # Skip views, helpers and assets when generating a new resource.
    config.api_only = true

    # 入力エラーの文（422 の details の message）を日本語で返す（config/locales/ja.yml）。
    # ja.yml にない文は英語（Rails の標準）で返す。gem（rails-i18n）は入れず、使う文だけを書いている。
    config.i18n.available_locales = %i[ja en]
    config.i18n.default_locale = :ja
    config.i18n.fallbacks = [ :en ]

    # 表の id は全部 UUID（Notion「DB 設計」§3、2026-12-05 TASK_08 の決定）。
    # bin/rails generate で作る新しい表とひも（references）も UUID になるようにする。
    config.generators do |g|
      g.orm :active_record, primary_key_type: :uuid
    end

    # ログイン状態は Rails 標準の暗号化 Cookie で持つ（Notion「認証の設計」2-3）。
    # API 専用の設定には Cookie とセッションの部品が入っていないので、ここで足す（gem は増えない）。
    # - JavaScript から読めない（httponly）、ほかのサイトからの送信には付かない（same_site: :lax）
    # - HTTPS だけ（secure）。開発とテストは http なので本番だけ
    # - expire_after：ブラウザ側の期限。使うたびに延びる。
    #   サーバー側でも最後に使った時刻を持って確かめる（ApplicationController）
    config.session_store :cookie_store,
      key: "_circle_session",
      expire_after: 14.days,
      httponly: true,
      same_site: :lax,
      secure: Rails.env.production?
    config.middleware.use ActionDispatch::Cookies
    config.middleware.use config.session_store, config.session_options
  end
end
