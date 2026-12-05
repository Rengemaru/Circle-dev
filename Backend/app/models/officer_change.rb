# 役員をまとめて入れ替える（PUT /circles/:circle_id/officers）。
#
# 1人ずつではなくまとめて入れ替えるのは、「部長と副部長を同時に替える」ときに、
# 途中で管理者が0人になる瞬間を作らないため（Notion「API 設計」サークルの管理）。
#
# 決まり：
# - 役は部長・副部長・会計だけ（開発者の決定。顧問は顧問の表で持つ）
# - 部長は1人まで、副部長は2人まで、会計は1人まで
# - 1人が持てる役は1つ
# - 役員にできるのは、そのサークルに在籍中の人だけ
# - 部長・副部長が0人になる入れ替えはできない
#
# position は役員登録届の行の位置（2 部長、3・4 副部長、5 会計。1 は顧問の行）。
class OfficerChange
  LIMITS = { "president" => 1, "vice_president" => 2, "treasurer" => 1 }.freeze
  POSITIONS = { "president" => [ 2 ], "vice_president" => [ 3, 4 ], "treasurer" => [ 5 ] }.freeze

  Error = Data.define(:field, :code, :message)

  attr_reader :errors

  # entries は [{ membership_id:, kind: }, ...]
  def initialize(circle, entries)
    @circle = circle
    @entries = entries.map { |entry| { membership_id: entry[:membership_id].to_s, kind: entry[:kind].to_s } }
    @errors = []
  end

  def valid?
    @errors = []
    check_kinds
    check_limits
    check_duplicates
    check_memberships
    check_admin_remains if @errors.empty?
    @errors.empty?
  end

  # 入れ替える。呼ぶ側でトランザクションを張る。返すのは新しい役員の一覧。
  def apply!
    @circle.officers.destroy_all
    used = Hash.new(0)
    @entries.map do |entry|
      position = POSITIONS.fetch(entry[:kind])[used[entry[:kind]]]
      used[entry[:kind]] += 1
      Officer.create!(circle: @circle, membership: memberships.fetch(entry[:membership_id]), kind: entry[:kind], position: position)
    end
  end

  private

  def memberships
    @memberships ||= @circle.memberships.active.where(id: @entries.pluck(:membership_id)).index_by(&:id)
  end

  def add_error(code, message)
    @errors << Error.new(field: "officers", code: code, message: message)
  end

  def check_kinds
    return if @entries.all? { |entry| LIMITS.key?(entry[:kind]) }

    add_error "invalid_kind", "役は部長・副部長・会計から選んでください"
  end

  def check_limits
    counts = @entries.pluck(:kind).tally
    add_error "too_many_presidents", "部長は1人までです" if counts.fetch("president", 0) > LIMITS["president"]
    add_error "too_many_vice_presidents", "副部長は2人までです" if counts.fetch("vice_president", 0) > LIMITS["vice_president"]
    add_error "too_many_treasurers", "会計は1人までです" if counts.fetch("treasurer", 0) > LIMITS["treasurer"]
  end

  def check_duplicates
    ids = @entries.pluck(:membership_id)
    add_error "duplicate_member", "同じ人に2つの役は付けられません" if ids.uniq.size != ids.size
  end

  def check_memberships
    return if @entries.all? { |entry| memberships.key?(entry[:membership_id]) }

    add_error "not_a_member", "役員にできるのは、このサークルに在籍中の人だけです"
  end

  def check_admin_remains
    return if @entries.any? { |entry| Officer::ADMIN_KINDS.include?(entry[:kind]) }

    add_error "no_admin", "部長か副部長を1人以上にしてください"
  end
end
