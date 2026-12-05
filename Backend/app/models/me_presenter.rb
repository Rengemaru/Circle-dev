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

  # 入部申請の状態。サークルごとに一番新しい申請を見て、申請中（pending）か却下（rejected）なら出す。
  # 受理された申請は出さない（部員になっていれば circles に出る）。申請した日の順。
  #
  # - ブロック中のサークルへの申請も、本人には「申請中」と見える（ブロックされたことを本人に見せない。要件メモ §2）。
  #   ブロック中の人の申請は管理者の一覧に出ないので、却下されることもない
  # - 却下のあとで申し込み直していれば、新しい申請（申請中）だけが出る
  # - いま部員のサークルの申請は出さない
  # - attempt は、そのサークルへの何回目の申請か（管理者の一覧と同じ数え方。消された履歴は数えない）
  def join_requests
    requests = @user.join_requests.includes(:circle).order(:created_at, :id).to_a
    member_of = @user.memberships.active.pluck(:circle_id)
    requests.group_by(&:circle_id).values.filter_map do |history|
      latest = history.last
      next unless latest.pending? || latest.rejected?
      next if member_of.include?(latest.circle_id) # 全体の管理者に管理者として指定されて部員になった、など

      { id: latest.id, circle_id: latest.circle_id, circle_name: latest.circle.name, status: latest.status,
        attempt: history.size, created_at: latest.created_at, decided_at: latest.rejected? ? latest.decided_at : nil }
    end.sort_by { |row| [ row[:created_at], row[:id] ] }
  end
end
