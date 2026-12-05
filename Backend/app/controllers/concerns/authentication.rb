# 全部の API に共通の確かめ（Notion「認証の設計」2-3、「API 設計」エラーの返し方）。
#
# 1. 書き込み（GET・HEAD 以外）は、送り元（Origin ヘッダー）が自分のサイトかを確かめる → 違えば 403
# 2. ログインしているか → していなければ 401
#    ログイン状態は最後に使ってから14日。使うたびに延びる
# 3. 停止中の人は 403。毎回 DB で確かめるので、Cookie が残っていても次の操作から止まる
#    停止中でもできる操作は、コントローラーで allow_suspended_user を書く
#
# ログインの前の口（ログインの開始・戻り・開発用の口）は skip_before_action :authenticate_user! で外す。
module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :verify_origin
    before_action :authenticate_user!
    before_action :reject_suspended_user!
  end

  class_methods do
    def allow_suspended_user(**options)
      skip_before_action :reject_suspended_user!, **options
    end
  end

  private

  def current_user
    return @current_user if defined?(@current_user)

    @current_user = find_user_from_session
  end

  # ログイン状態を作る。前のログイン状態は捨てる（ほかの人の Cookie を引き継がない）。
  # 持つのは利用者の番号と最後に使った時刻だけ。Microsoft のアクセストークンなどは持たない。
  def start_session(user)
    reset_session
    session[:user_id] = user.id
    session[:last_seen_at] = Time.current.to_i
    @current_user = user
  end

  def end_session
    reset_session
    @current_user = nil
  end

  def find_user_from_session
    user_id = session[:user_id]
    last_seen_at = session[:last_seen_at]
    return nil if user_id.blank? || last_seen_at.blank?

    if Time.zone.at(last_seen_at) < AuthConfig::SESSION_TTL.ago
      reset_session
      return nil
    end

    user = User.find_by(id: user_id)
    if user
      session[:last_seen_at] = Time.current.to_i
    else
      reset_session
    end
    user
  end

  def verify_origin
    return if request.get? || request.head?
    return if AuthConfig.current.origin_allowed?(request.headers["Origin"])

    render_error :forbidden, "origin_not_allowed", "このサイトからの操作は受け付けていません"
  end

  def authenticate_user!
    render_error :unauthorized, "unauthorized", "ログインしてください" unless current_user
  end

  def reject_suspended_user!
    render_error :forbidden, "suspended", "このアカウントは停止されています" if current_user&.suspended?
  end

  # 全体の管理者だけの操作で使う。設定（SUPER_ADMIN_EMAILS）と毎回比べる。
  def require_super_admin!
    render_error :forbidden, "forbidden", "この操作の権限がありません" unless current_user&.super_admin?
  end

  # エラーは全部同じ形で返す：{ "error": { "code": ..., "message": ..., "details": [...] } }
  def render_error(status, code, message, details: [])
    render json: { error: { code: code, message: message, details: details } }, status: status
  end
end
