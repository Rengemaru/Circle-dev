# 役員の一覧の形（OfficersController と、全体の管理者の「管理者の指定」Admin::CirclesController#officers で共通）。
module OfficerRows
  extend ActiveSupport::Concern

  private

  def officers_json(circle)
    circle.officers.includes(membership: :user).map { |officer| officer_row(officer) }
  end

  def officer_row(officer)
    {
      id: officer.id,
      kind: officer.kind,
      title: officer.title,
      position: officer.position,
      membership_id: officer.membership_id,
      user: user_summary(officer.membership.user)
    }
  end

  # 操作の記録に書く形（入れ替えの前と後）
  def officer_audit_rows(circle)
    circle.officers.includes(membership: :user).map do |officer|
      { kind: officer.kind, membership_id: officer.membership_id, user_id: officer.membership.user_id,
        user_name: officer.membership.user.name }
    end
  end
end
