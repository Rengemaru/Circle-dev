require "test_helper"

# 自分（GET /api/v1/me）と初回登録（POST /api/v1/me）。
class MeTest < ActionDispatch::IntegrationTest
  def register(params)
    post "/api/v1/me", params: params, headers: { "Origin" => ORIGIN }, as: :json
  end

  def new_student
    User.create!(entra_oid: "me-test-1", email: "h9912345@example.com", student_id: "9912345")
  end

  test "自分のプロフィール、入っているサークルと役が返る" do
    sign_in_as users(:president)
    get "/api/v1/me"
    assert_response :ok

    user = json["user"]
    assert_equal "9900001", user["student_id"]
    assert_equal "架空 一郎", user["name"]
    assert_equal "000-0000-0001", user["phone"], "自分の /me には電話番号を返す"
    assert_equal true, user["registered"]
    assert_equal false, user["super_admin"]
    assert_equal false, user["suspended"]

    circle = json["circles"].find { |c| c["id"] == circles(:alpha).id }
    assert_equal "架空サークルA", circle["name"]
    assert_equal [ "president" ], circle["roles"]
    assert_equal true, circle["admin"]
  end

  test "一般の部員は管理者ではない。退部した所属は出ない" do
    sign_in_as users(:member)
    get "/api/v1/me"
    alpha = json["circles"].select { |c| c["id"] == circles(:alpha).id }
    assert_equal 1, alpha.size
    assert_equal false, alpha.first["admin"]
  end

  test "申請中の入部申請が返る" do
    JoinRequest.create!(circle: circles(:beta), user: users(:unaffiliated), status: :pending)
    sign_in_as users(:unaffiliated)
    get "/api/v1/me"
    assert_equal [], json["circles"]
    request = json["join_requests"].find { |r| r["circle_id"] == circles(:beta).id }
    assert_equal "pending", request["status"]
    assert_equal "架空サークルB", request["circle_name"]
  end

  test "未登録なら registered: false" do
    sign_in_as new_student
    get "/api/v1/me"
    assert_equal false, json.dig("user", "registered")
  end

  test "初回登録：氏名などを入れると登録ずみになる" do
    sign_in_as new_student
    register(name: "架空 新人", phone: "000-0000-0099", graduation_year: 2030, keep_after_graduation: false)
    assert_response :ok
    assert_equal true, json.dig("user", "registered")
    assert_equal "架空 新人", json.dig("user", "name")
    assert_equal 2030, json.dig("user", "graduation_year")
  end

  test "初回登録：学生番号を送っても無視する（本人は書き換えられない）" do
    sign_in_as new_student
    register(name: "架空 新人", keep_after_graduation: true, student_id: "9900099")
    assert_response :ok
    assert_equal "9912345", json.dig("user", "student_id")
    assert_equal "9912345", User.find_by!(entra_oid: "me-test-1").student_id
  end

  test "初回登録：学生番号のない人は氏名だけで登録できる" do
    staff = User.create!(entra_oid: "me-test-2", email: "shokuin.kakuu2@example.com")
    sign_in_as staff
    register(name: "架空 職員二")
    assert_response :ok
    assert_equal true, json.dig("user", "registered")
    assert_nil json.dig("user", "student_id")
  end

  test "初回登録：氏名がないと 422。項目ごとの理由が返る" do
    sign_in_as new_student
    register(name: "", keep_after_graduation: true)
    assert_response :unprocessable_entity
    assert_equal "validation_failed", json.dig("error", "code")
    assert_includes json.dig("error", "details").map { |d| d["field"] }, "name"
    name = json.dig("error", "details").find { |d| d["field"] == "name" }
    assert_equal [ "blank", "氏名を入力してください" ], name.values_at("code", "message"), "モデルの決まりの文も日本語"
  end

  test "初回登録：学生は卒業後に残すかを選ばないと 422" do
    sign_in_as new_student
    register(name: "架空 新人")
    assert_response :unprocessable_entity
    assert_includes json.dig("error", "details").map { |d| d["field"] }, "keep_after_graduation"
  end

  test "登録ずみの人がもう一度登録すると 409" do
    sign_in_as users(:member)
    register(name: "別の名前", keep_after_graduation: true)
    assert_response :conflict
    assert_equal "already_registered", json.dig("error", "code")
    assert_equal "架空 三子", users(:member).reload.name
  end

  test "全体の管理者は、設定（SUPER_ADMIN_EMAILS）に書いたアドレスの人だけ" do
    sign_in_as users(:super_admin)
    get "/api/v1/me"
    assert_equal true, json.dig("user", "super_admin")

    sign_in_as users(:president)
    get "/api/v1/me"
    assert_equal false, json.dig("user", "super_admin"), "部長でも全体の管理者ではない"
  end

  test "設定から外すと、次の操作から全体の管理者として扱われない" do
    sign_in_as users(:super_admin)
    with_auth_config(super_admin_emails: []) do
      get "/api/v1/me"
      assert_equal false, json.dig("user", "super_admin")
    end
  end
end
