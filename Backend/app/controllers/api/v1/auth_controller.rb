# ログインの口。
#
# Microsoft のログイン（Notion「認証の設計」2-3）：
#   GET  /api/v1/auth/login    … 合言葉（CSRF トークン）入りのフォームを返し、自動で POST する。
#                                 ?return_to= でログイン後に戻る画面のパスを受け取る（ReturnTo の決まりで確かめる）
#   POST /api/v1/auth/login    … OmniAuth が受けて Microsoft のログイン画面へ送る（合言葉がないと通らない）
#   GET  /api/v1/auth/callback … Microsoft から戻る所。本人を確かめて Cookie を出し、戻り先（なければ /）へ送る
#                                 失敗したら /login?error=...（戻り先があれば &return_to=...）へ送る
#
# 開発用のログイン口（開発とテストだけ。本番とデモには経路がない）：
#   POST /api/v1/auth/dev_login … 架空の利用者のアドレスを送ると、その人で入れる。
#                                 return_to を送ると、同じ決まりで確かめた戻り先を返事に入れる（画面がそこへ進む）
#
# どちらも SignIn を通る（テナントとドメインの確認、学生番号の取り出し）。
module Api
  module V1
    class AuthController < ApplicationController
      include ActionController::RequestForgeryProtection

      skip_before_action :authenticate_user!
      skip_before_action :reject_suspended_user!

      LOGIN_FORM = <<~HTML.freeze
        <!doctype html>
        <html lang="ja">
        <head><meta charset="utf-8"><title>ログイン</title></head>
        <body>
          <form id="login" method="post" action="%<action>s">
            <input type="hidden" name="authenticity_token" value="%<token>s">
            <noscript><button type="submit">Microsoft でログインする</button></noscript>
          </form>
          <script>document.getElementById("login").submit();</script>
        </body>
        </html>
      HTML

      def login
        session[:return_to] = ReturnTo.sanitize(params[:return_to])
        html = format(LOGIN_FORM, action: AuthConfig::REQUEST_PATH, token: ERB::Util.html_escape(form_authenticity_token))
        render html: html.html_safe, content_type: "text/html" # rubocop:disable Rails/OutputSafety
      end

      def callback
        raw_info = request.env.dig("omniauth.auth", "extra", "raw_info") || {}
        email = raw_info["preferred_username"].presence || raw_info["email"]
        user = SignIn.new(AuthConfig.current).call(oid: raw_info["oid"], tid: raw_info["tid"], email: email, name: raw_info["name"])
        return_to = ReturnTo.sanitize(session[:return_to])
        start_session(user) # 前のログイン状態ごと戻り先も消える
        redirect_to return_to, allow_other_host: false
      rescue SignIn::Denied => e
        redirect_to_login_page(e.code)
      end

      # Microsoft 側で失敗したとき（取り消した、合言葉が合わない、など）。OmniAuth から回ってくる。
      def failure
        redirect_to_login_page(:login_failed)
      end

      def dev_login
        email = params[:email]
        return render_error(:unprocessable_entity, "invalid_params", "email を送ってください") if email.blank?

        config = AuthConfig.current
        existing = User.find_by(email: email.to_s.downcase)
        oid = existing&.entra_oid || "dev-#{Digest::UUID.uuid_v5(Digest::UUID::URL_NAMESPACE, email.to_s.downcase)}"
        user = SignIn.new(config).call(oid: oid, tid: config.tenant_id, email: email.to_s)
        start_session(user)
        render json: MePresenter.new(user).as_json.merge(return_to: ReturnTo.sanitize(params[:return_to]))
      rescue SignIn::Denied => e
        render_error :forbidden, e.code.to_s, "このアカウントではログインできません"
      end

      private

      # ログイン画面へ戻す。戻り先が正しいときだけ付けて、やり直したときも元の画面へ行けるようにする。
      def redirect_to_login_page(error)
        query = { error: error }
        return_to = ReturnTo.sanitize(session[:return_to])
        query[:return_to] = return_to unless return_to == ReturnTo::DEFAULT
        redirect_to "/login?#{query.to_query}", allow_other_host: false
      end
    end
  end
end
