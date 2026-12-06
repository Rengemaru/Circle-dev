module Documents
  # 定義ファイルの「値の出どころ」（auto・default・roster の source・member_list の candidates）を、
  # その時点のサークルの情報から引く。出どころの一覧は FormPackages::Catalog::SOURCES。
  #
  # 返す形：
  #   1つの値 … 文字（なければ nil）
  #   1人     … { "faculty", "department", "student_id", "name", "phone", "user_id" }（いなければ nil）
  #   並び    … 行の並び。部員の行は { "user_id", "student_id", "name" }
  #
  # ほかの書類から引く出どころ（document を渡したときだけ引ける。渡さなければ nil）：
  #   event.<項目名>    … その書類の行事の、申請（event: new の種類）の一番新しい確定の版の同じ項目。
  #                       申請の確定を後で取り消しても、最後に確定した版の値を使う
  #   previous.<項目名> … 同じサークルの同じ種類で、いちばん最近確定した、ほかの書類の値
  # 項目名が部品の頭の名前（person や money_table の key）のときは、record で元の内容ごと受け取り、
  # Content が <key>_<後ろの名前> を1つずつ写す。
  class Sources
    DATE_ZONE = "Asia/Tokyo".freeze
    OFFICER_ROWS = 7
    PREFIXED = /\A(#{FormPackages::Catalog::SOURCE_PREFIXES.join('|')})\.([a-z0-9_]+)\z/

    def initialize(circle:, user:, document: nil)
      @circle = circle
      @user = user
      @document = document
    end

    def known?(source) = FormPackages::Catalog::SOURCES.key?(source) || PREFIXED.match?(source.to_s)

    # 行事の申請の、一番新しい確定の版の内容（sample.json と同じ形）。申請がない・確定したことがなければ nil
    def self.application_data(event)
      return nil if event.nil?

      application = event.documents.where(kind: DocumentKind.ids_linked("new")).order(:created_at, :id).first
      confirmed_data(application)
    end

    # 書類の一番新しい確定の版の内容。確定したことがなければ nil
    def self.confirmed_data(document)
      version = document&.versions&.reverse&.find(&:kind_confirm?)
      kind = version && DocumentKind.find(document.kind, version.template_set)
      kind && Snapshot.read(kind, version)
    end

    # event.◯◯ / previous.◯◯ → [ 元の書類の内容, 項目名 ]。ほかの出どころ・元の書類がないときは nil
    def record(source)
      prefix, key = source.to_s.match(PREFIXED)&.captures
      data = case prefix
      when "event" then event_data
      when "previous" then previous_data
      end
      data && [ data, key ]
    end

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
      else
        data, key = record(source)
        data && data[key]
      end
    end

    def self.today = Time.find_zone!(DATE_ZONE).today

    # 部員から1人選ぶ欄に入れる形。学部・学科は学生番号の最初の2桁から引く（対応表になければ空）。
    # 書類に書くので、対応表の短い名前（「学部」「学科」を付けない。TASK_22）を入れる。
    def person(user)
      return nil if user.nil?

      department = Department.on_form(user.student_id.to_s[0, 2])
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

    def event_data
      return @event_data if defined?(@event_data)

      @event_data = self.class.application_data(@document&.event)
    end

    def previous_data
      return @previous_data if defined?(@previous_data)

      previous = @document && @circle.documents.where(kind: @document.kind).where.not(confirmed_at: nil).where.not(id: @document.id)
                                     .order(confirmed_at: :desc, id: :asc).first
      @previous_data = self.class.confirmed_data(previous)
    end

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
