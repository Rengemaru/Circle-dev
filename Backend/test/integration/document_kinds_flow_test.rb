require "test_helper"

# 行事の申請のほかの5種類も、同じ口で「作る → 保存 → 確定 → PDF」が通る。
# 記入内容は、それぞれのまとまりの sample.json（架空）を使う。
# 人が並ぶ欄は sample.json の架空の人ではなく、テストの架空のサークルの部員から入る（部員でない人は載せられないため）。
class DocumentKindsFlowTest < ActionDispatch::IntegrationTest
  include PdfTestHelpers

  setup do
    Department.table = { "99" => { "faculty" => "架空学部", "department" => "架空学科", "faculty_short" => "架空", "department_short" => "架空" } }
    @alpha = circles(:alpha)
    sign_in_as users(:president)
  end
  teardown { Department.table = nil }

  def sample(kind)
    JSON.parse(File.read(Rails.root.join("form_packages", kind, DocumentKind.latest_version(kind), "sample.json"))).except("_note")
  end

  # 作る → 保存 → 確定 → PDF。返すのは [ 書類の ID, 確定した内容, PDF の文字, 枚数 ]
  # 画面と同じように、作ったときに返ってきた内容（自動で入った値）に、sample.json の値を重ねて送る。
  def run_flow(kind, content, **create_params)
    api :post, "/api/v1/circles/#{@alpha.id}/documents", kind: kind, **create_params
    assert_response :created, response.body
    id = json["document"]["id"]
    content = json["document"]["content"].merge(content)
    api :post, "/api/v1/documents/#{id}/versions", kind: "save", base_version: 0, content: content
    assert_response :created, response.body
    api :post, "/api/v1/documents/#{id}/versions", kind: "confirm", base_version: 1
    assert_response :created, response.body
    confirmed = json["document"]["content"]
    api :get, "/api/v1/documents/#{id}/pdf"
    assert_response :ok
    pages = pdf_pages(response.body)
    [ id, confirmed, pages.map { |page| text_runs(page).map(&:text).join }.join.gsub(/\s/, ""), pages.size ]
  end

  test "報告書・会計報告：申請が確定した行事から作り、sample.json の内容で通る" do
    content = sample("event_report")
    _id, confirmed, text, pages = run_flow("event_report", content, event_id: events(:alpha_autumn).id)
    assert_equal 2, pages
    assert_equal 3980, confirmed["settlement_total"]
    assert_equal "架空サークルA", confirmed["circle_name"]
    [ "第3回学内ボードゲーム交流会（架空）", "架空キャンパス1号館101教室", "3,980", "予定どおり実施した。" ].each { |value| assert_includes text, value }
  end

  test "役員・人員登録届：役員を役職で決まった7行に並べ、部員を学生番号の順に並べる" do
    Membership.create!(circle: @alpha, user: users(:unaffiliated), joined_at: Time.current)
    treasurer = Officer.create!(circle: @alpha, membership: Membership.find_by!(user: users(:unaffiliated)), kind: :treasurer, position: 5)
    # 代表者は部員から選ぶ欄。sample.json の架空の人は部員でないので、最初から入っている部長のままにする
    _id, confirmed, text, pages = run_flow("officer_registration", sample("officer_registration").except("representative_student_id", "representative_name"))
    assert_equal 2, pages, "60人以下なので、役員登録届と人員登録（1〜60）の2枚"
    rows = confirmed["officers"]
    assert_equal 7, rows.size
    assert_equal [ "教授", "架空 顧問", "000-0000-0100" ], rows[0].values_at("position", "name", "phone")
    assert_equal [ "9900001", "架空 一郎", "000-0000-0001" ], rows[1].values_at("position", "name", "phone")
    assert_equal "架空 二郎", rows[2]["name"]
    assert_nil rows[3], "副部長が1人なら4行目は空"
    assert_equal treasurer.membership.user.name, rows[4]["name"]
    assert_equal [ "広報", "架空 三子" ], rows[5].values_at("role", "name")
    assert_nil rows[6]
    assert_equal %w[9900001 9900002 9900003 9900006], confirmed["members"].map { |row| row["student_id"] }
    assert_equal [ "9900001", "架空 一郎" ], confirmed.values_at("representative_student_id", "representative_name")
    [ "架空サークルA", "架空顧問", "架空一郎", "架空六郎", "9900006", "広報" ].each { |value| assert_includes text, value }

    # 版の中の人に分けて持つ（役員は行の位置、全部員は all_members）
    version = Document.order(:created_at).last.latest_version
    assert_equal [ 1, 2, 3, 5, 6 ], version.people.select(&:officers?).map(&:position)
    assert_equal 4, version.people.count(&:all_members?)
    assert_nil version.content["members"]
  end

  test "新入部員登録届：「入部届がまだ」の人が最初から並び、確定すると印が「届に載せた」になる。取り消すと「まだ」に戻る" do
    api :post, "/api/v1/circles/#{@alpha.id}/documents", kind: "new_member_registration"
    assert_equal [ "9900003" ], json["document"]["content"]["new_members"].map { |row| row["student_id"] }

    content = sample("new_member_registration").merge("new_members" => [ { "student_id" => "9900003" } ])
    id, confirmed, text, = run_flow("new_member_registration", content)
    assert_equal [ "架空 三子" ], confirmed["new_members"].map { |row| row["name"] }
    assert_equal "架空 一郎", confirmed["representative_name"]
    [ "架空サークルA", "架空三子", "9900003" ].each { |value| assert_includes text, value }
    assert memberships(:member_alpha).reload.entry_form_listed?
    assert memberships(:president_alpha).reload.entry_form_submitted?, "載せていない人の印は変わらない"

    api :post, "/api/v1/documents/#{id}/unconfirm"
    assert_response :ok
    assert memberships(:member_alpha).reload.entry_form_not_yet?
    assert_equal [ memberships(:member_alpha).id ], AuditLog.where(action: "unconfirm_document").last.detail["unmarked_membership_ids"]
  end

  test "新入部員登録届：確定の後で「提出ずみ」にした人の印は、取り消しても戻さない" do
    id, = run_flow("new_member_registration", sample("new_member_registration").merge("new_members" => [ { "student_id" => "9900003" } ]))
    memberships(:member_alpha).update!(entry_form: :submitted)
    api :post, "/api/v1/documents/#{id}/unconfirm"
    assert memberships(:member_alpha).reload.entry_form_submitted?
  end

  test "退部届：載せた人の印が「届に載せた」になり、在籍中の人は確定した時点で退部になる。取り消すと、その確定で退部になった人だけ在籍に戻る" do
    # 架空 二郎は先に「退部にする」で退部にしてある人。架空 三子は在籍中のまま届に足す人
    memberships(:vice_president_alpha).officers.destroy_all
    memberships(:vice_president_alpha).update!(withdrawn_at: 2.days.ago, withdrawal_form: :not_yet)

    api :post, "/api/v1/circles/#{@alpha.id}/documents", kind: "withdrawal_notice"
    id = json["document"]["id"]
    assert_equal [ "9900002" ], json["document"]["content"]["withdrawn_members"].map { |row| row["student_id"] }

    content = sample("withdrawal_notice").merge("withdrawn_members" => [ { "student_id" => "9900002" }, { "student_id" => "9900003" } ])
    api :post, "/api/v1/documents/#{id}/versions", kind: "save", base_version: 0, content: content
    assert_response :created, response.body
    assert memberships(:member_alpha).reload.active?, "保存しただけでは退部にしない"

    api :post, "/api/v1/documents/#{id}/versions", kind: "confirm", base_version: 1
    assert_response :created, response.body
    assert memberships(:vice_president_alpha).reload.withdrawal_form_listed?
    member = memberships(:member_alpha).reload
    assert_not member.active?
    assert member.withdrawal_form_listed?
    assert_empty member.officers, "役員だった人は役員からも外れる"
    assert_equal [ users(:member).id ], AuditLog.where(action: "confirm_document").last.detail["withdrawn_user_ids"]

    api :get, "/api/v1/documents/#{id}/pdf"
    text = pdf_pages(response.body).map { |page| text_runs(page).map(&:text).join }.join.gsub(/\s/, "")
    [ "架空二郎", "架空三子", "9900002", "9900003" ].each { |value| assert_includes text, value }

    api :post, "/api/v1/documents/#{id}/unconfirm"
    assert_response :ok
    member.reload
    assert member.active?, "その確定で退部になった人は在籍に戻る"
    assert member.withdrawal_form_not_applicable?
    vice = memberships(:vice_president_alpha).reload
    assert_not vice.active?, "先に退部にしてあった人は退部のまま"
    assert vice.withdrawal_form_not_yet?
    detail = AuditLog.where(action: "unconfirm_document").last.detail
    assert_equal [ [ member.id ], [ vice.id ] ], detail.values_at("rejoined_membership_ids", "unmarked_membership_ids")
  end

  test "クラブハウス・誓約書：sample.json の内容で通る。年度は提出日から計算する" do
    content = sample("clubhouse")
    api :post, "/api/v1/circles/#{@alpha.id}/documents", kind: "clubhouse"
    assert_equal "A-101", json["document"]["content"]["clubhouse_room"], "部室番号はサークルの設定から入る"

    _id, confirmed, text, pages = run_flow("clubhouse", content)
    assert_equal 2, pages
    assert_equal 9, confirmed["clubhouse_fiscal_year"], "2027-04-12 は令和9年度"
    assert_equal [ "架空サークルA", "架空A", "架空 顧問", "架空 一郎", "000-0000-0001" ],
                 confirmed.values_at("circle_name", "circle_short_name", "advisor_name", "representative_name", "representative_phone")
    [ "架空サークルA", "架空A", "203", "架空一郎", "9900001" ].each { |value| assert_includes text, value }
  end
end
