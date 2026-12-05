# GET /api/v1/me の返事の形。自分の情報なので電話番号も返す（電話番号を返す3か所の1つ）。
class MePresenter
  def initialize(user)
    @user = user
  end

  def as_json(*)
    {
      user: {
        id: @user.id,
        email: @user.email,
        student_id: @user.student_id,
        name: @user.name,
        phone: @user.phone,
        graduation_year: @user.graduation_year,
        keep_after_graduation: @user.keep_after_graduation,
        registered: @user.registered?,
        super_admin: @user.super_admin?,
        suspended: @user.suspended?
      },
      circles: circles,
      join_requests: join_requests
    }
  end

  private

  # 在籍中のサークルと、そこでの役。admin は部長か副部長なら true。
  def circles
    @user.memberships.active.includes(:circle, :officers).order(:joined_at).map do |membership|
      roles = membership.officers.map(&:kind)
      {
        id: membership.circle.id,
        name: membership.circle.name,
        roles: roles,
        admin: membership.officers.any?(&:admin?)
      }
    end
  end

  # 申請中の入部申請。ブロック中のサークルへの申請も、本人には「申請中」と見える。
  def join_requests
    @user.join_requests.pending.includes(:circle).order(:created_at).map do |request|
      { id: request.id, circle_id: request.circle_id, circle_name: request.circle.name, status: request.status }
    end
  end
end
