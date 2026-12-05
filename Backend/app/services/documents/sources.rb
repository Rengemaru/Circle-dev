module Documents
  # 定義ファイルの「値の出どころ」（auto・default・roster の source・member_list の candidates）を、
  # その時点のサークルの情報から引く。出どころの一覧は FormPackages::Catalog::SOURCES。
  #
  # 返す形：
  #   1つの値 … 文字（なければ nil）
  #   1人     … { "faculty", "department", "student_id", "name", "phone", "user_id" }（いなければ nil）
  #   並び    … 行の並び。部員の行は { "user_id", "student_id", "name" }
  #
  # event.<項目名> と previous.<項目名> は、まだ引かない（報告書を行事から引き継ぐ流れは次のタスク）。nil を返す。
  class Sources
    DATE_ZONE = "Asia/Tokyo".freeze
    OFFICER_ROWS = 7

    def initialize(circle:, user:)
      @circle = circle
      @user = user
    end

    def known?(source) = FormPackages::Catalog::SOURCES.key?(source)

    def resolve(source)
      case source
      when "circle.name" then @circle.name
      when "circle.short_name" then @circle.short_name.presence || @circle.name
      when "circle.room_number" then @circle.room_number
      when "circle.advisor" then @circle.advisors.first&.name
      when "circle.president" then person(president)
      when "circle.officers" then officer_rows.compact
      when "circle.officer_rows" then officer_rows
      when "circle.members" then member_rows(active_members)
      when "circle.pending_entry" then member_rows(active_members.where(entry_form: :not_yet))
      when "circle.pending_withdrawal" then member_rows(withdrawn_members.where(withdrawal_form: :not_yet))
      when "me" then person(@user)
      when "today" then self.class.today.iso8601
      end
    end

    def self.today = Time.find_zone!(DATE_ZONE).today

    # 部員から1人選ぶ欄に入れる形。学部・学科は学生番号の最初の2桁から引く（対応表になければ空）。
    def person(user)
      return nil if user.nil?

      department = Department.find(user.student_id.to_s[0, 2])
      {
        "faculty" => department&.dig(:faculty),
        "department" => department&.dig(:department),
        "student_id" => user.student_id,
        "name" => user.name,
        "phone" => user.phone,
        "user_id" => user.id
      }
    end

    # 役員を、役職で決まった7行に並べる。
    #   1 顧問（並びの1人目）、2 部長、3・4 副部長、5 会計、6・7 その他（役名は title）。いない行は nil。
    # 列は様式のとおり：position は顧問なら職名、学生なら学生番号。role を書くのは6・7行目だけ。
    def officer_rows
      officers = @circle.officers.includes(membership: :user).to_a
      by_kind = officers.group_by(&:kind)
      advisor = @circle.advisors.first
      rows = Array.new(OFFICER_ROWS)
      rows[0] = { "position" => advisor.title, "name" => advisor.name, "phone" => advisor.phone } if advisor
      rows[1] = officer_row(by_kind["president"]&.first)
      rows[2] = officer_row(by_kind["vice_president"]&.first)
      rows[3] = officer_row(by_kind["vice_president"]&.second)
      rows[4] = officer_row(by_kind["treasurer"]&.first)
      rows[5] = officer_row(by_kind["other"]&.first, with_role: true)
      rows[6] = officer_row(by_kind["other"]&.second, with_role: true)
      rows
    end

    private

    def president
      @circle.officers.where(kind: :president).includes(membership: :user).first&.membership&.user
    end

    def officer_row(officer, with_role: false)
      return nil if officer.nil?

      user = officer.membership.user
      row = { "position" => user.student_id, "name" => user.name, "phone" => user.phone,
              "user_id" => user.id, "student_id" => user.student_id }
      row["role"] = officer.title if with_role
      row
    end

    # 名簿と届に載るのは学生番号のある人だけ。並びは学生番号の順。
    def active_members = @circle.memberships.active

    # 同じ人が何度も退部していても、行は1つにする（member_rows が学生番号でまとめる）
    def withdrawn_members = @circle.memberships.where.not(withdrawn_at: nil)

    def member_rows(memberships)
      User.where(id: memberships.select(:user_id)).where.not(student_id: nil).order(:student_id).map do |user|
        { "user_id" => user.id, "student_id" => user.student_id, "name" => user.name }
      end
    end
  end
end
