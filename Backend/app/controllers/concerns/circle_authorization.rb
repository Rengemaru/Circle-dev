# サークルごとの権限を確かめる共通の部品（Notion「API 設計」§2、「テスト設計」3-1）。
#
# 役割は4つ：
#   全体（:super_admin）… 設定 SUPER_ADMIN_EMAILS の人。どのサークルの管理者の操作もできる
#   管理者（:admin）    … そのサークルの部長・副部長（officers の表で決まる。権限を別の列に持たない）
#   部員（:member）     … そのサークルに在籍中の人
#   それ以外（nil）     … 無所属の人、ほかのサークルの部員
#
# 返し方：
#   部員でない人には 404（そのサークルや、その中のものがあることを知らせない）
#   部員だが管理者でない人が管理者の操作をしたら 403
#   ログインしていない人の 401 と、停止中の人の 403 は、Authentication が先に返す
#
# 使い方（コントローラーで）：
#   circle = circle_for_member!(params[:circle_id])   # 部員・管理者・全体だけ通る
#   circle = circle_for_admin!(params[:circle_id])    # 管理者・全体だけ通る
#   require_admin_of!(join_request.circle)            # /join_requests/:id のように、もの から サークルを引くとき
#
# 止まっているサークル（circles.status が inactive）は読むだけ（開発者の決定・2026-12-05）：
#   書き込みの操作では、権限を確かめた後に require_active!(circle) を呼ぶ → 止まっていれば 403（circle_suspended）
#   全体の管理者も同じ。直したいときは、全体の管理者が再開してから直す。読む操作と PDF は通す
#
# 役割は毎回 DB から引く。役員を入れ替えたら、次の操作から切り替わる。
module CircleAuthorization
  extend ActiveSupport::Concern

  private

  def role_in(circle)
    return :super_admin if current_user.super_admin?

    membership = current_user.memberships.active.find_by(circle_id: circle.id)
    return nil if membership.nil?

    membership.officers.admins.exists? ? :admin : :member
  end

  def admin_of?(circle)
    %i[super_admin admin].include?(role_in(circle))
  end

  def require_member_of!(circle)
    raise ApiResponses::NotFound if role_in(circle).nil?

    circle
  end

  def require_admin_of!(circle)
    role = role_in(circle)
    raise ApiResponses::NotFound if role.nil?
    raise ApiResponses::Forbidden if role == :member

    circle
  end

  def require_active!(circle)
    raise ApiResponses::CircleSuspended unless circle.active?

    circle
  end

  def circle_for_member!(id)
    require_member_of!(find_circle!(id))
  end

  def circle_for_admin!(id)
    require_admin_of!(find_circle!(id))
  end

  def find_circle!(id)
    Circle.find_by(id: id) || raise(ApiResponses::NotFound)
  end
end
