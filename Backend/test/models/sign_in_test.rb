require "test_helper"

# ログインの共通の処理。本物のログイン（Microsoft）と開発用の口の両方がここを通る。
class SignInTest < ActiveSupport::TestCase
  def tenant
    Rails.application.config.x.auth.tenant_id
  end

  def sign_in(**identity)
    SignIn.new(Rails.application.config.x.auth).call(**{ tid: tenant, name: "架空 新人" }.merge(identity))
  end

  test "初めての人は利用者ができ、メールアドレスから学生番号が入る" do
    user = assert_difference("User.count", 1) do
      sign_in(oid: "new-oid-1", email: "h9912345@example.com")
    end
    assert_equal "9912345", user.student_id
    assert_equal "h9912345@example.com", user.email
    assert_not user.registered?
  end

  test "アドレスは小文字にそろえて持つ" do
    user = sign_in(oid: "new-oid-2", email: "H9912346@Example.com")
    assert_equal "h9912346@example.com", user.email
    assert_equal "9912346", user.student_id
  end

  test "形が合わないアドレスの人は、学生番号なしで入れる" do
    user = sign_in(oid: "new-oid-3", email: "shokuin.kakuu@example.com")
    assert_nil user.student_id
  end

  test "2回目からは同じ利用者で入る。学生番号は書き換わらない" do
    user = users(:member)
    assert_no_difference("User.count") do
      signed_in = sign_in(oid: user.entra_oid, email: "x9999999@example.com")
      assert_equal user.id, signed_in.id
      assert_equal "9900003", signed_in.reload.student_id
    end
  end

  test "許していないドメインは入れない" do
    error = assert_raises(SignIn::Denied) { sign_in(oid: "new-oid-4", email: "h9912347@gmail.example") }
    assert_equal :domain_not_allowed, error.code
    assert_nil User.find_by(entra_oid: "new-oid-4")
  end

  test "許していないテナントは入れない" do
    error = assert_raises(SignIn::Denied) { sign_in(oid: "new-oid-5", email: "h9912348@example.com", tid: "other-tenant") }
    assert_equal :tenant_not_allowed, error.code
  end

  test "テナントの番号がない返事は入れない" do
    error = assert_raises(SignIn::Denied) { sign_in(oid: "new-oid-6", email: "h9912349@example.com", tid: nil) }
    assert_equal :tenant_not_allowed, error.code
  end

  test "Microsoft の利用者番号がない返事は入れない" do
    assert_raises(SignIn::Denied) { sign_in(oid: nil, email: "h9912350@example.com") }
  end

  test "すでにほかの人が持っている学生番号のアドレスでは、新しく入れない" do
    error = assert_raises(SignIn::Denied) { sign_in(oid: "new-oid-7", email: "y9900003@example.com") }
    assert_equal :student_id_taken, error.code
  end
end
