require "test_helper"

# 書類の API（作る → 自動保存 → 保存 → 確定 → PDF）。行事の申請で一通り確かめる。
class DocumentsTest < ActionDispatch::IntegrationTest
  include PdfTestHelpers

  setup do
    Department.table = { "99" => { "faculty" => "架空学部", "department" => "架空学科", "faculty_short" => "架空", "department_short" => "架空" } }
    @alpha = circles(:alpha)
  end
  teardown { Department.table = nil }

  # 行事の申請に書く中身（架空）。必須は全部埋めてある
  def application_content(overrides = {})
    {
      campus: "学内", event_kind: "行事", event_name: "架空の秋の交流会", purpose: "部員どうしの交流のため",
      start_at: "2027-10-02T10:00", end_at: "2027-10-03T16:30", venue: "架空キャンパス 1号館", stay: "宿泊あり", lodging: "架空の宿",
      responsible_faculty: "架空学部", responsible_department: "架空学科", responsible_student_id: "9900003",
      responsible_name: "架空 三子", responsible_phone: "000-0000-0003",
      participants: [ { student_id: "9900003" }, { student_id: "9900001" } ],
      leader_name: "架空 顧問",
      schedule_day1: [ { time: "10:00", plan: "集合" } ], schedule_day2: [ { time: "16:30", plan: "解散" } ],
      budget_transport_amount: 3000, budget_transport_detail: "電車", budget_transport_funding: [ "部費" ],
      budget_other_amount: 1200, budget_income_amount: 200,
      facility_use: "使わない", submitted_on: "2027-09-20"
    }.merge(overrides)
  end

  def create_application
    api :post, "/api/v1/circles/#{@alpha.id}/documents", kind: "event_application"
    assert_response :created
    json["document"]
  end

  def save_version(id, kind:, base_version:, content: nil, message: nil)
    api :post, "/api/v1/documents/#{id}/versions", { kind:, base_version:, content:, message: }.compact
  end

  def pdf_text(bytes) = pdf_pages(bytes).map { |page| text_runs(page).map(&:text).join }.join.gsub(/\s/, "")

  # ---- 完了条件1：作る → 自動保存 → 保存 → 確定 → PDF ----

  test "行事の申請を、作る → 自動保存 → 保存 → 確定 → PDF まで通す" do
    sign_in_as users(:member)

    # 作る：自動で入る項目が埋まり、行事が1つできる。版はまだない
    document = assert_difference -> { Event.count } => 1, -> { DocumentVersion.count } => 0 do
      create_application
    end
    id = document["id"]
    assert_equal @alpha.id, document["circle_id"]
    assert_equal [ "draft", 0, "v3", "initial" ], document.values_at("status", "version", "template_set", "content_source")
    content = document["content"]
    assert_equal "架空サークルA", content["circle_name"]
    assert_equal "架空 顧問", content["advisor_name"]
    assert_equal [ "架空", "架空", "9900003", "架空 三子", "000-0000-0003" ],
                 content.values_at("responsible_faculty", "responsible_department", "responsible_student_id", "responsible_name", "responsible_phone")
    assert_equal Documents::Sources.today.iso8601, content["submitted_on"]
    assert_equal 0, content["participant_count"]
    assert_includes document["missing"].map { |item| item["field"] }, "event_name"
    assert_equal({ "edit" => true, "confirm" => true, "unconfirm" => false, "delete" => false, "revert" => false, "duplicate" => false,
                   "pdf" => false, "read_only_reason" => nil }, document["permissions"])

    # 自動保存：控えができるが、版は増えない
    assert_no_difference -> { DocumentVersion.count } do
      api :put, "/api/v1/documents/#{id}/autosave", base_version: 0, content: { event_name: "架空の秋の交流会（書きかけ）" }
    end
    assert_response :ok
    assert json["autosave"]["mine"]
    api :get, "/api/v1/documents/#{id}"
    assert_equal "autosave", json["document"]["content_source"]
    assert_equal "架空の秋の交流会（書きかけ）", json["document"]["content"]["event_name"]

    # 保存：版1ができ、控えが消える。計算（人数、日付、合計、日数）はサーバーがやる
    assert_difference -> { DocumentVersion.count } => 1, -> { AuditLog.count } => 0 do
      save_version(id, kind: "save", base_version: 0, content: application_content, message: "最初の保存")
    end
    assert_response :created
    saved = json["document"]
    assert_equal [ "draft", 1, "version", nil, [] ], saved.values_at("status", "version", "content_source", "autosave", "missing")
    assert_equal 2, saved["content"]["participant_count"]
    assert_equal %w[9900001 9900003], saved["content"]["participants"].map { |row| row["student_id"] }, "名簿は学生番号の順"
    assert_equal [ "架空 一郎", "架空 三子" ], saved["content"]["participants"].map { |row| row["name"] }
    assert_equal [ "2027-10-02", "2027-10-03", "" ], saved["content"].values_at("schedule_day1_date", "schedule_day2_date", "schedule_day3_date")
    assert_equal 4000, saved["content"]["budget_total"], "(A)+(B)+(C)+(D)−(E)"
    assert_equal [ "", "", "2" ], saved["content"].values_at("facility_duration_hours", "facility_duration_minutes", "facility_duration_days")

    # 人が並ぶ部分は version_people に入り、content には入らない
    version = Document.find(id).latest_version
    assert_equal "最初の保存", version.message
    assert_nil version.content["participants"]
    assert_nil version.content["responsible_name"]
    assert_equal [ users(:president).id, users(:member).id ], version.people.select(&:participants?).map(&:user_id)
    assert_equal users(:member).id, version.people.find(&:responsible?).user_id

    # 確定前は PDF を出せない
    api :get, "/api/v1/documents/#{id}/pdf"
    assert_response :conflict
    assert_equal "not_confirmed", error_code

    # 確定：版2（confirm）ができ、行事の写しが更新され、操作の記録が1行増える
    assert_difference -> { DocumentVersion.count } => 1, -> { AuditLog.where(action: "confirm_document").count } => 1 do
      save_version(id, kind: "confirm", base_version: 1)
    end
    assert_response :created
    confirmed = json["document"]
    assert_equal [ "confirmed", 2 ], confirmed.values_at("status", "version")
    assert_equal "confirmed", confirmed["permissions"]["read_only_reason"]
    assert confirmed["permissions"]["pdf"]
    assert_equal "架空の秋の交流会", Document.find(id).event.name

    # PDF：記入した値が入っている。学内・泊まり・施設なしなので、参加願（学内）・名簿・予定表・予算書の4枚
    api :get, "/api/v1/documents/#{id}/pdf"
    assert_response :ok
    assert_equal "application/pdf", response.media_type
    assert_equal 4, pdf_pages(response.body).size
    text = pdf_text(response.body)
    [ "架空の秋の交流会", "架空サークルA", "架空三子", "架空一郎", "9900001", "架空キャンパス1号館", "集合", "3,000" ].each do |value|
      assert_includes text, value
    end

    # 版の一覧と、版の内容
    api :get, "/api/v1/documents/#{id}/versions"
    assert_equal [ [ 2, "confirm" ], [ 1, "save" ] ], json["versions"].map { |row| row.values_at("number", "kind") }
    api :get, "/api/v1/documents/#{id}/versions/1"
    assert_equal "架空の秋の交流会", json["version"]["content"]["event_name"]
    assert_equal 2, json["version"]["content"]["participants"].size
    api :get, "/api/v1/documents/#{id}/versions/9"
    assert_response :not_found

    # 保存の版（版1）からは PDF を出せない
    api :get, "/api/v1/documents/#{id}/pdf?version=1"
    assert_response :conflict
  end

  test "自動で入る項目は、保存のたびにその時点の値で入れ直す（画面から送っても変えられない）" do
    sign_in_as users(:member)
    id = create_application["id"]
    save_version(id, kind: "save", base_version: 0,
                     content: application_content(circle_name: "勝手な名前", advisor_name: "勝手な顧問", participant_count: 99, responsible_name: "勝手な氏名"))
    assert_equal [ "架空サークルA", "架空 顧問", 2, "架空 三子" ],
                 json["document"]["content"].values_at("circle_name", "advisor_name", "participant_count", "responsible_name")

    advisors(:alpha_advisor).update!(name: "架空 新顧問")
    save_version(id, kind: "save", base_version: 1)
    assert_equal "架空 新顧問", json["document"]["content"]["advisor_name"]
    assert_equal "架空 新顧問", Document.find(id).latest_version.content["advisor_name"]
  end

  # ---- 一覧 ----

  test "一覧は q・kind・status・author_id で絞れる。一般の部員には、管理者だけの種類が出ない" do
    sign_in_as users(:member)
    api :get, "/api/v1/circles/#{@alpha.id}/documents"
    assert_response :ok
    assert_equal 3, json["total"]
    assert_equal [ "event_application" ], json["documents"].map { |row| row["kind"] }.uniq
    assert(json["documents"].none? { |row| row.to_s.include?("000-0000") }, "一覧に電話番号を入れない")

    api :get, "/api/v1/circles/#{@alpha.id}/documents", status: "confirmed"
    assert_equal [ "架空の確定ずみ行事" ], json["documents"].map { |row| row["title"] }
    api :get, "/api/v1/circles/#{@alpha.id}/documents", q: "下書き"
    assert_equal [ documents(:alpha_draft_application).id ], json["documents"].map { |row| row["id"] }
    api :get, "/api/v1/circles/#{@alpha.id}/documents", author_id: users(:president).id
    assert_equal [ documents(:alpha_camp_application).id ], json["documents"].map { |row| row["id"] }
    api :get, "/api/v1/circles/#{@alpha.id}/documents", status: "unknown"
    assert_response :unprocessable_entity

    sign_in_as users(:president)
    api :get, "/api/v1/circles/#{@alpha.id}/documents"
    assert_equal 4, json["total"]
    api :get, "/api/v1/circles/#{@alpha.id}/documents", kind: "officer_registration"
    assert_equal [ documents(:alpha_officer_report).id ], json["documents"].map { |row| row["id"] }
  end

  # ---- 管理者だけの種類 ----

  test "一般の部員には、管理者だけの種類が一覧に出ず、作れず（403）、開くと 404" do
    sign_in_as users(:member)
    api :get, "/api/v1/circles/#{@alpha.id}/document_kinds"
    assert_equal %w[event_application event_report], json["document_kinds"].map { |row| row["kind"] }
    assert_equal [ "new", "confirmed" ], json["document_kinds"].map { |row| row["event"] }, "行事から作る種類か（定義の event）も返す"
    api :get, "/api/v1/circles/#{@alpha.id}/document_kinds/clubhouse"
    assert_response :not_found
    assert_no_difference -> { Document.count } do
      api :post, "/api/v1/circles/#{@alpha.id}/documents", kind: "clubhouse"
    end
    assert_response :forbidden

    report = documents(:alpha_officer_report)
    [ [ :get, "" ], [ :get, "/versions" ], [ :get, "/versions/1" ], [ :get, "/pdf" ], [ :put, "/autosave" ], [ :post, "/versions" ],
      [ :post, "/unconfirm" ], [ :delete, "" ] ].each do |method, suffix|
      api method, "/api/v1/documents/#{report.id}#{suffix}"
      assert_response :not_found, "#{method} #{suffix}"
    end

    sign_in_as users(:president)
    api :get, "/api/v1/circles/#{@alpha.id}/document_kinds"
    assert_equal 6, json["document_kinds"].size
    assert_equal 4, json["document_kinds"].count { |row| row["event"].nil? }, "行事と関係ない種類は event が null"
    api :get, "/api/v1/documents/#{report.id}"
    assert_response :ok
  end

  test "種類の定義ファイルは、版を指定して読める。ない種類・ない版は 404" do
    sign_in_as users(:member)
    api :get, "/api/v1/circles/#{@alpha.id}/document_kinds/event_application"
    assert_equal [ "v3", "v3", 3 ], [ json["document_kind"]["version"], json["document_kind"]["latest_version"], json["document_kind"]["definition"]["version"] ]
    api :get, "/api/v1/circles/#{@alpha.id}/document_kinds/event_application", version: "v1"
    assert_equal 1, json["document_kind"]["definition"]["version"]
    api :get, "/api/v1/circles/#{@alpha.id}/document_kinds/event_application", version: "v99"
    assert_response :not_found
    api :get, "/api/v1/circles/#{@alpha.id}/document_kinds/..%2F..%2Fconfig"
    assert_response :not_found
    api :post, "/api/v1/circles/#{@alpha.id}/documents", kind: "no_such_kind"
    assert_response :unprocessable_entity
  end

  # ---- 409 ----

  test "2人が同じ版をもとに保存すると、後からの人は 409（version_conflict）" do
    draft = documents(:alpha_draft_application)
    sign_in_as users(:member)
    save_version(draft.id, kind: "save", base_version: 1, content: { event_name: "先に保存" })
    assert_response :created

    sign_in_as users(:president)
    assert_no_difference -> { DocumentVersion.count } do
      save_version(draft.id, kind: "save", base_version: 1, content: { event_name: "後から保存" })
    end
    assert_response :conflict
    assert_equal "version_conflict", error_code
    save_version(draft.id, kind: "save", base_version: 2, content: { event_name: "後から保存" })
    assert_response :created
  end

  test "ほかの人の控えがあるとき、自動保存も保存も 409。引き継ぐと持ち主が変わり、元の持ち主が 409 になる" do
    camp = documents(:alpha_camp_application) # member の控えがある
    sign_in_as users(:president)
    api :get, "/api/v1/documents/#{camp.id}"
    assert_equal [ "editing_by_other", false ], [ json["document"]["permissions"]["read_only_reason"], json["document"]["autosave"]["mine"] ]
    assert_equal "架空 三子", json["document"]["autosave"]["author"]["name"]

    api :put, "/api/v1/documents/#{camp.id}/autosave", base_version: 1, content: { event_name: "横から" }
    assert_response :conflict
    assert_equal "autosave_conflict", error_code
    save_version(camp.id, kind: "save", base_version: 1, content: { event_name: "横から" })
    assert_response :conflict
    assert_equal "autosave_conflict", error_code

    api :put, "/api/v1/documents/#{camp.id}/autosave", takeover: true
    assert_response :ok
    assert_equal users(:president).id, camp.reload.autosave_author_id
    assert_equal "架空の夏合宿（控え）", camp.autosave["event_name"], "引き継ぐと、控えの中身はそのまま"

    sign_in_as users(:member)
    api :put, "/api/v1/documents/#{camp.id}/autosave", base_version: 1, content: { event_name: "元の持ち主" }
    assert_response :conflict
  end

  test "確定ずみの書類は、取り消すまで保存も自動保存もできない（409）。消すこともできない" do
    confirmed = documents(:alpha_confirmed_application)
    sign_in_as users(:president)
    api :put, "/api/v1/documents/#{confirmed.id}/autosave", base_version: 1, content: { event_name: "直したい" }
    assert_response :conflict
    assert_equal "document_confirmed", error_code
    save_version(confirmed.id, kind: "save", base_version: 1, content: { event_name: "直したい" })
    assert_response :conflict
    assert_equal "document_confirmed", error_code
    assert_no_difference -> { Document.count } do
      api :delete, "/api/v1/documents/#{confirmed.id}"
    end
    assert_response :conflict
    assert_equal "document_confirmed", error_code
  end

  test "確定を取り消すと、同じ内容で保存の版が1つ増え、また直せる。一般の部員は取り消せない" do
    confirmed = documents(:alpha_confirmed_application)
    sign_in_as users(:member)
    api :post, "/api/v1/documents/#{confirmed.id}/unconfirm"
    assert_response :forbidden

    sign_in_as users(:vice_president)
    assert_difference -> { confirmed.versions.count } => 1, -> { AuditLog.where(action: "unconfirm_document").count } => 1 do
      api :post, "/api/v1/documents/#{confirmed.id}/unconfirm"
    end
    assert_response :ok
    assert_equal [ "draft", 2 ], json["document"].values_at("status", "version")
    latest = confirmed.reload.latest_version
    assert_equal [ "save", document_versions(:alpha_confirmed_application_v1).content, "架空 二郎" ], [ latest.kind, latest.content, latest.author_name ]
    assert_nil confirmed.confirmed_at

    api :post, "/api/v1/documents/#{confirmed.id}/unconfirm"
    assert_response :conflict
    assert_equal "not_confirmed", error_code
    save_version(confirmed.id, kind: "save", base_version: 2, content: { event_name: "直した" })
    assert_response :created
    api :get, "/api/v1/documents/#{confirmed.id}/pdf?version=1"
    assert_response :ok, "前に確定した版の PDF は、取り消した後も出せる"
  end

  test "書類を消すと、版も一緒に消え、操作の記録が残る。一般の部員は消せない" do
    sign_in_as users(:president)
    id = create_application["id"]
    save_version(id, kind: "save", base_version: 0, content: application_content)
    sign_in_as users(:member)
    api :delete, "/api/v1/documents/#{id}"
    assert_response :forbidden

    sign_in_as users(:president)
    assert_difference -> { Document.count } => -1, -> { DocumentVersion.count } => -1, -> { Event.count } => -1,
                      -> { AuditLog.where(action: "delete_document").count } => 1 do
      api :delete, "/api/v1/documents/#{id}"
    end
    assert_response :no_content
    assert_equal "架空の秋の交流会", AuditLog.where(action: "delete_document").last.detail["title"]
  end

  # ---- 422 ----

  test "定義ファイルの決まりに合わないと 422。版は増えず、操作の記録も増えない" do
    sign_in_as users(:member)
    id = create_application["id"]
    cases = {
      { event_name: "あ" * 43 } => [ "event_name", "too_long" ],
      { campus: "海外" } => [ "campus", "inclusion" ],
      { start_at: "あした" } => [ "start_at", "invalid" ],
      { end_at: "2027-10-01T10:00" } => [ "end_at", "before_start" ],
      { end_at: "2027-10-08T10:00" } => [ "end_at", "too_many_days" ],
      { schedule_day1: Array.new(25) { { time: "10:00", plan: "予定" } } } => [ "schedule_day1", "too_many_rows" ],
      { schedule_day2: [ { time: "10:00", plan: "あ" * 21 } ] } => [ "schedule_day2", "too_long" ],
      { schedule_day3: [ { time: "10:00", plan: "3日目はない" } ] } => [ "schedule_day3", "out_of_range" ],
      { budget_other_amount: 10_000_000 } => [ "budget_other_amount", "out_of_range" ],
      { budget_other_amount: "たくさん" } => [ "budget_other_amount", "invalid" ],
      { budget_transport_funding: [ "へそくり" ] } => [ "budget_transport_funding", "inclusion" ],
      { cost_personal: -1 } => [ "cost_personal", "out_of_range" ],
      { participants: [ { student_id: "9900004" } ] } => [ "participants", "not_member" ], # ほかのサークルの部員
      { responsible_student_id: "9900004" } => [ "responsible_student_id", "not_member" ]
    }
    cases.each do |override, (field, code)|
      assert_no_difference -> { DocumentVersion.count }, -> { AuditLog.count } do
        save_version(id, kind: "save", base_version: 0, content: application_content(override))
      end
      assert_response :unprocessable_entity, override.to_s
      assert_equal "validation_failed", error_code
      assert_includes json["error"]["details"].map { |detail| detail.values_at("field", "code") }, [ field, code ], override.to_s
    end
    api :post, "/api/v1/documents/#{id}/versions", kind: "publish", content: "文字"
    assert_equal %w[inclusion invalid invalid], error_detail_codes
  end

  test "枠に入らないと 422。FormPdf::ContentError の details をそのまま返す" do
    sign_in_as users(:member)
    id = create_application["id"]
    # 字数の上限（144字）には入るが、改行が多くて 8pt まで縮めても枠に入らない目的
    save_version(id, kind: "save", base_version: 0, content: application_content(purpose: Array.new(70, "あ").join("\n")))
    assert_response :unprocessable_entity
    detail = json["error"]["details"].first
    assert_equal [ "too_long", "purpose", "sankanegai_gakunai", 1 ], detail.values_at("code", "field", "template", "sheet")
  end

  test "入力もれ（必須が空）は、保存はできるが確定はできない（422）" do
    sign_in_as users(:member)
    id = create_application["id"]
    content = application_content(event_name: "", purpose: nil, responsible_phone: "")
    save_version(id, kind: "save", base_version: 0, content: content)
    assert_response :created
    assert_equal [ [ "行事の基本", "event_name", "行事名" ], [ "行事の基本", "purpose", "目的" ], [ "使用責任者", "responsible_phone", "使用責任者（電話番号）" ] ],
                 json["document"]["missing"].map { |item| item.values_at("section", "field", "label") }

    assert_no_difference -> { DocumentVersion.count }, -> { AuditLog.count } do
      save_version(id, kind: "confirm", base_version: 1)
    end
    assert_response :unprocessable_entity
    assert_equal [ %w[event_name blank], %w[purpose blank], %w[responsible_phone blank] ], json["error"]["details"].map { |detail| detail.values_at("field", "code") }
    assert_nil Document.find(id).confirmed_at
  end

  test "出ないセクション（施設を使わない）の必須は、入力もれに数えない。使うにすると数える" do
    sign_in_as users(:member)
    id = create_application["id"]
    save_version(id, kind: "save", base_version: 0, content: application_content(facility_use: "使う"))
    assert_equal [ "facility_place" ], json["document"]["missing"].map { |item| item["field"] }
  end

  # ---- 参加者の候補 ----

  test "参加者の候補は、在籍中で学生番号のある人の id・学生番号・氏名だけ。電話番号は返さない" do
    sign_in_as users(:member)
    api :get, "/api/v1/circles/#{@alpha.id}/members/selectable"
    assert_response :ok
    assert_equal %w[9900001 9900002 9900003], json["members"].map { |row| row["student_id"] }
    assert_equal %w[id name student_id], json["members"].first.keys.sort
    assert_not_includes response.body, "000-0000"

    api :get, "/api/v1/circles/#{@alpha.id}/members/selectable", sources: "circle.pending_withdrawal,circle.members"
    assert_response :forbidden, "届の候補は管理者だけ"
    api :get, "/api/v1/circles/#{@alpha.id}/members/selectable", sources: "circle.name"
    assert_response :unprocessable_entity

    memberships(:member_alpha).update!(withdrawn_at: Time.current, withdrawal_form: :not_yet)
    sign_in_as users(:president)
    api :get, "/api/v1/circles/#{@alpha.id}/members/selectable"
    assert_equal %w[9900001 9900002], json["members"].map { |row| row["student_id"] }
    api :get, "/api/v1/circles/#{@alpha.id}/members/selectable", sources: "circle.pending_withdrawal,circle.members"
    assert_equal %w[9900001 9900002 9900003], json["members"].map { |row| row["student_id"] }
  end

  # ---- 版と様式 ----

  test "古い版の定義ファイルで確定した書類は、新しい版があっても、作ったときの版の様式で PDF が出る" do
    report = documents(:alpha_officer_report) # v1 で確定。今の一番新しい版は v2
    sign_in_as users(:president)
    api :get, "/api/v1/documents/#{report.id}"
    assert_equal "v1", json["document"]["template_set"]
    api :get, "/api/v1/documents/#{report.id}/pdf"
    assert_response :ok
    assert_includes pdf_text(response.body), "架空サークルA"
  end

  test "卒業して「残さない」を選んだ人は、版の内容でも PDF でも「匿名」になる" do
    version = document_versions(:alpha_confirmed_application_v1)
    version.people.create!(list: :participants, position: 1, anonymized: true)
    version.people.create!(list: :participants, position: 2, user: users(:president), student_id: "9900001", name: "架空 一郎")
    sign_in_as users(:member)
    api :get, "/api/v1/documents/#{version.document_id}/versions/1"
    assert_equal [ { "name" => "匿名" }, { "user_id" => users(:president).id, "student_id" => "9900001", "name" => "架空 一郎" } ],
                 json["version"]["content"]["participants"]
    api :get, "/api/v1/documents/#{version.document_id}/pdf"
    assert_includes pdf_text(response.body), "匿名"
  end
end
