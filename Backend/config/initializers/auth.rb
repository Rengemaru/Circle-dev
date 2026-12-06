# 認証の設定。くわしくは Notion「認証の設計」。
#
# 値はすべて環境変数から読む（見本はリポジトリの一番上の .env.example）。
# 開発とテストは、何も書かなくても動く既定値を持つ（架空の値。本物のテナントではない）。
# 本番は既定値を持たない。足りない値や、開発用のログイン口を有効にする設定があれば、起動を止める。
#
# 決まりはここ1か所にまとめる：
# - 許すテナントとメールのドメイン
# - メールアドレスから学生番号を取り出す決まり（AUTH_STUDENT_ID_PATTERN）
# - 全体の管理者（SUPER_ADMIN_EMAILS）
# - 書き込みを受け付ける送り元（APP_ORIGINS）
AuthConfig = Data.define(
  :rails_env,
  :mode,                 # "dev"（開発用のログイン口）か "entra"（Microsoft のログイン）
  :tenant_id,            # 許す Microsoft の組織（テナント）の番号
  :client_id,            # Entra に登録したアプリの番号
  :client_secret,        # そのアプリの秘密の鍵
  :allowed_email_domain, # 許すメールのドメイン（本番は fukuyama-u.ac.jp）
  :student_id_pattern,   # @ より前に当てる正規表現。student_id という名前の部分が学生番号
  :super_admin_emails,   # 全体の管理者のアドレス（小文字）
  :app_origins           # 書き込みを受け付ける送り元（画面の住所）
)

class AuthConfig
  class Invalid < StandardError; end

  MODES = %w[dev entra].freeze
  # 開発用のログイン口を置いてよい環境。ほかの環境（本番・デモ）には経路そのものを置かない。
  DEV_LOGIN_ENVIRONMENTS = %w[development test].freeze
  # 大学のアドレスは「学部の記号1文字＋7桁の学生番号」（架空の例：h1234567@...）
  DEFAULT_STUDENT_ID_PATTERN = '\A[a-z](?<student_id>[0-9]{7})\z'.freeze
  # ログイン状態は最後に使ってから14日（開発者の決定・2026-12-05）
  SESSION_TTL = 14.days
  REQUEST_PATH = "/api/v1/auth/login".freeze
  CALLBACK_PATH = "/api/v1/auth/callback".freeze

  # 開発とテストの既定値。すべて架空。example.com は実在しないドメイン。
  LOCAL_DEFAULTS = {
    "AUTH_MODE" => "dev",
    "ENTRA_TENANT_ID" => "00000000-0000-0000-0000-00000000d0e0",
    "AUTH_ALLOWED_EMAIL_DOMAIN" => "example.com",
    "SUPER_ADMIN_EMAILS" => "kanri@example.com",
    "APP_ORIGINS" => {
      "development" => "http://localhost:3000,http://localhost:3001",
      "test" => "http://www.example.com"
    }
  }.freeze

  # テストでは環境変数を読まず、いつも既定値を使う名前。
  # APP_ORIGINS は、テストの送り元（Rails のテストの住所 www.example.com）と合っていないと書き込みが全部 403 になる。
  # compose.yaml の backend には開発用の APP_ORIGINS が入っているので、docker compose run backend bin/rails test でも
  # 外さずに通るように、テストではここで決まった値にする。
  TEST_FIXED = %w[APP_ORIGINS].freeze

  REQUIRED_OUTSIDE_DEV =%w[ENTRA_TENANT_ID ENTRA_CLIENT_ID ENTRA_CLIENT_SECRET AUTH_ALLOWED_EMAIL_DOMAIN APP_ORIGINS].freeze

  def self.from_env(rails_env, env)
    rails_env = rails_env.to_s
    local = DEV_LOGIN_ENVIRONMENTS.include?(rails_env)
    read = lambda do |name|
      value = env[name].presence unless rails_env == "test" && TEST_FIXED.include?(name)
      next value if value || !local

      default = LOCAL_DEFAULTS[name]
      default.is_a?(Hash) ? default[rails_env] : default
    end

    new(
      rails_env: rails_env,
      mode: read.call("AUTH_MODE"),
      tenant_id: read.call("ENTRA_TENANT_ID"),
      client_id: read.call("ENTRA_CLIENT_ID"),
      client_secret: read.call("ENTRA_CLIENT_SECRET"),
      allowed_email_domain: read.call("AUTH_ALLOWED_EMAIL_DOMAIN")&.downcase,
      student_id_pattern: Regexp.new(env["AUTH_STUDENT_ID_PATTERN"].presence || DEFAULT_STUDENT_ID_PATTERN, Regexp::IGNORECASE),
      super_admin_emails: split_list(read.call("SUPER_ADMIN_EMAILS")).map(&:downcase),
      app_origins: split_list(read.call("APP_ORIGINS"))
    )
  end

  def self.split_list(value)
    value.to_s.split(",").map(&:strip).reject(&:empty?)
  end

  def self.current
    Rails.application.config.x.auth
  end

  # 足りない値や危ない設定があれば、理由を書いて止める。
  def validate!
    raise Invalid, "AUTH_MODE は #{MODES.join(' か ')} にする（今は #{mode.inspect}）" unless MODES.include?(mode)

    if mode == "dev" && !DEV_LOGIN_ENVIRONMENTS.include?(rails_env)
      raise Invalid, "AUTH_MODE=dev（開発用のログイン口）は #{rails_env} では使えない。AUTH_MODE=entra にする"
    end

    if mode == "entra"
      missing = {
        "ENTRA_TENANT_ID" => tenant_id, "ENTRA_CLIENT_ID" => client_id, "ENTRA_CLIENT_SECRET" => client_secret,
        "AUTH_ALLOWED_EMAIL_DOMAIN" => allowed_email_domain, "APP_ORIGINS" => app_origins.presence
      }.select { |_name, value| value.blank? }.keys
      raise Invalid, "認証の設定が足りない：#{missing.join('、')}" if missing.any?
    end

    self
  end

  def dev_login_enabled?
    mode == "dev" && DEV_LOGIN_ENVIRONMENTS.include?(rails_env)
  end

  def email_allowed?(email)
    return false if email.blank? || allowed_email_domain.blank?

    local, domain, rest = email.to_s.downcase.split("@", -1)
    rest.nil? && local.present? && domain == allowed_email_domain
  end

  # 形が合わないアドレス（教職員など）は nil（学生番号なし）。
  def student_id_from(email)
    local = email.to_s.split("@", 2).first
    student_id_pattern.match(local)&.[](:student_id)
  end

  def super_admin?(email)
    email.present? && super_admin_emails.include?(email.downcase)
  end

  def origin_allowed?(origin)
    origin.present? && app_origins.include?(origin)
  end

  # Microsoft（Entra ID）のログインの設定。
  def entra_options
    {
      client_id: client_id,
      client_secret: client_secret,
      tenant_id: tenant_id,
      request_path: REQUEST_PATH,
      callback_path: CALLBACK_PATH,
      # 毎回アカウントを選ばせる（共用パソコンで前の人のまま入らないように）
      authorize_params: { prompt: "select_account" },
      # 開始のときに ?prompt=none などを送られても、上の決まりを変えさせない
      setup: ->(env) { Rack::Request.new(env).delete_param("prompt") }
    }
  end
end

Rails.application.config.x.auth = AuthConfig.from_env(Rails.env, ENV).validate!

# Microsoft のログイン。開始（POST /api/v1/auth/login）と戻り（/api/v1/auth/callback）は OmniAuth が受ける。
# 開始は POST だけで、Rails の CSRF の合言葉が要る（omniauth-rails_csrf_protection）。
# 失敗したら Api::V1::AuthController#failure に回す。
OmniAuth.config.logger = Rails.logger
OmniAuth.config.on_failure = ->(env) { Api::V1::AuthController.action(:failure).call(env) }
Rails.application.config.middleware.use OmniAuth::Builder do
  provider :entra_id, AuthConfig.current.entra_options
end
