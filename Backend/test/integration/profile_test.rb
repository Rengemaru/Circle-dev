require "test_helper"

# プロフィールを直す（PATCH /api/v1/me）。
class ProfileTest < ActionDispatch::IntegrationTest
  test "プロフィールを直せる" do
    sign_in_as users(:member)
    api :patch, "/api/v1/me", name: "架空 三子（改）", phone: "000-0000-0033", graduation_year: 2030, keep_after_graduation: true
    assert_response :ok
    assert_equal "架空 三子（改）", json.dig("user", "name")
    assert_equal "000-0000-0033", json.dig("user", "phone")
    assert_equal 2030, json.dig("user", "graduation_year")
    assert_equal true, json.dig("user", "keep_after_graduation")
  end

  test "送らなかった項目は変わらない" do
    sign_in_as users(:member)
    api :patch, "/api/v1/me", phone: "000-0000-0034"
    assert_response :ok
    assert_equal "架空 三子", json.dig("user", "name")
    assert_equal "000-0000-0034", json.dig("user", "phone")
  end

  test "学生番号を送っても変わらない" do
    sign_in_as users(:member)
    api :patch, "/api/v1/me", name: "架空 三子", student_id: "9900099"
    assert_response :ok
    assert_equal "9900003", json.dig("user", "student_id")
    assert_equal "9900003", users(:member).reload.student_id
  end

  test "氏名を空にはできない（422）" do
    sign_in_as users(:member)
    api :patch, "/api/v1/me", name: ""
    assert_response :unprocessable_entity
    assert_equal "validation_failed", error_code
    assert_includes json.dig("error", "details").map { |detail| detail["field"] }, "name"
    assert_equal "架空 三子", users(:member).reload.name
  end

  test "学生番号のない人が直せるのは氏名だけ" do
    sign_in_as users(:staff)
    api :patch, "/api/v1/me", name: "架空 職員（改）", phone: "000-0000-0055", graduation_year: 2030
    assert_response :ok
    assert_equal "架空 職員（改）", json.dig("user", "name")
    assert_nil json.dig("user", "phone")
    assert_nil json.dig("user", "graduation_year")
  end

  test "初回登録の前は直せない（409）" do
    sign_in_as User.create!(entra_oid: "profile-test-1", email: "h9912346@example.com", student_id: "9912346")
    api :patch, "/api/v1/me", name: "架空 新人"
    assert_response :conflict
    assert_equal "not_registered", error_code
  end
end
