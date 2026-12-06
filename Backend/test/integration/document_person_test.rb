require "test_helper"
require "support/document_api_helpers"

# 部員から1人選ぶ欄（person。行事の申請の責任者など）に、選んだ部員の学部・学科・電話番号が入る（TASK_19）。値はすべて架空。
#
# 開発者の決定（2026-12-06）：保存のときにサーバーで埋める。前の内容から学生番号が変わったとき（ほかの人を選んだとき）だけ、
# 選んだ部員の登録の値で入れ直す。変わっていなければ、画面で直した値をそのまま使う。新しい口は作らない
# （電話番号を返すのは、書類の内容の中だけ。API 設計 §4）。
class DocumentPersonTest < ActionDispatch::IntegrationTest
  include DocumentApiHelpers

  setup do
    Department.table = { "99" => { "faculty" => "架空学部", "department" => "架空学科", "faculty_short" => "架空", "department_short" => "架空" } }
    sign_in_as users(:member) # 作った人（member、9900003）が責任者の初期値
    @document = create_application
    @id = @document["id"]
  end

  teardown { Department.table = nil }

  def responsible(content)
    content.slice("responsible_faculty", "responsible_department", "responsible_student_id", "responsible_name", "responsible_phone").values
  end

  # 画面は学生番号と氏名だけを差し替え、学部・学科・電話番号は前の人（作った人）のまま送ってくる
  def pick(student_id, name, phone: "000-0000-0003")
    { responsible_faculty: "架空学部", responsible_department: "架空学科", responsible_student_id: student_id,
      responsible_name: name, responsible_phone: phone }
  end

  test "初期値は作った人。ほかの部員を選んで自動保存すると、その人の登録の学部・学科・電話番号が入る" do
    assert_equal [ "架空", "架空", "9900003", "架空 三子", "000-0000-0003" ], responsible(@document["content"])

    api :put, "/api/v1/documents/#{@id}/autosave", base_version: 0, content: pick("9900001", "違う名前")
    assert_response :ok
    assert_equal [ "架空", "架空", "9900001", "架空 一郎", "000-0000-0001" ], responsible(json["content"])
    api :get, "/api/v1/documents/#{@id}"
    assert_equal "000-0000-0001", json["document"]["content"]["responsible_phone"]
  end

  test "同じ人のままなら、画面で直した電話番号をそのまま残す" do
    api :put, "/api/v1/documents/#{@id}/autosave", base_version: 0, content: pick("9900001", "架空 一郎")
    api :put, "/api/v1/documents/#{@id}/autosave", base_version: 0, content: pick("9900001", "架空 一郎", phone: "000-1111-2222")
    assert_equal "000-1111-2222", json["content"]["responsible_phone"]

    save_version(@id, kind: "save", base_version: 0)
    assert_response :created
    assert_equal "000-1111-2222", json["document"]["content"]["responsible_phone"]
  end

  test "保存のときも埋める（控えを使わず content を送ったとき）" do
    save_version(@id, kind: "save", base_version: 0, content: application_content.merge(pick("9900002", "架空 二郎")))
    assert_response :created
    assert_equal [ "架空", "架空", "9900002", "架空 二郎", "000-0000-0002" ], responsible(json["document"]["content"])

    # 版1から別の人に選び直して保存
    save_version(@id, kind: "save", base_version: 1, content: application_content.merge(pick("9900001", "架空 一郎", phone: "000-0000-0002")))
    assert_equal "000-0000-0001", json["document"]["content"]["responsible_phone"]
  end

  test "部員でない学生番号は、これまでどおり 422（ほかのサークルの人の電話番号は入らない）" do
    save_version(@id, kind: "save", base_version: 0, content: application_content.merge(pick("9900004", "架空 四郎")))
    assert_response :unprocessable_entity
    assert_not_includes response.body, "000-0000-0004"
  end
end
