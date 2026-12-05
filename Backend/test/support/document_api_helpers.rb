# 書類の API のテストで共通に使う下準備（行事の申請を作って保存する）。値はすべて架空。
module DocumentApiHelpers
  # 行事の申請に書く中身。必須は全部埋めてある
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

  def create_application(circle = circles(:alpha))
    api :post, "/api/v1/circles/#{circle.id}/documents", kind: "event_application"
    assert_response :created, response.body
    json["document"]
  end

  def save_version(id, kind:, base_version:, content: nil, message: nil)
    api :post, "/api/v1/documents/#{id}/versions", { kind:, base_version:, content:, message: }.compact
  end

  # 作って、版1を保存する。返すのは書類の ID
  def saved_application(content = application_content)
    id = create_application["id"]
    save_version(id, kind: "save", base_version: 0, content: content)
    assert_response :created, response.body
    id
  end

  # 定義ファイルの版を、ブロックの間だけ差し替える（様式が変わったときの動きを確かめるため。form_packages は触らない）
  def with_document_kind(id, version, data)
    cache = DocumentKind.send(:cache)
    original = cache[[ id, version ]]
    cache[[ id, version ]] = DocumentKind.new(id, version, data)
    yield
  ensure
    cache[[ id, version ]] = original
  end
end
