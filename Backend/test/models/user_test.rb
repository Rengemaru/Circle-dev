require "test_helper"

class UserTest < ActiveSupport::TestCase
  def build_user(**attrs)
    User.new({ entra_oid: SecureRandom.uuid, email: "kakuu@example.com" }.merge(attrs))
  end

  test "架空の利用者は正しい" do
    assert users(:president).valid?
  end

  test "学生番号は7桁の数字だけ通る" do
    assert build_user(student_id: "9912345").valid?
    %w[991234 99123456 99a2345 ９９１２３４５].each do |bad|
      user = build_user(student_id: bad)
      assert_not user.valid?, "#{bad} が通ってしまった"
      assert user.errors.of_kind?(:student_id, :invalid)
    end
  end

  test "学生番号は重複できない（モデル）" do
    user = build_user(student_id: users(:president).student_id)
    assert_not user.valid?
    assert user.errors.of_kind?(:student_id, :taken)
  end

  test "学生番号は重複できない（DB）" do
    user = build_user(student_id: users(:president).student_id)
    assert_raises(ActiveRecord::RecordNotUnique) { user.save!(validate: false) }
  end

  test "DB も7桁の数字以外の学生番号を受け付けない" do
    user = build_user(student_id: "abc")
    assert_raises(ActiveRecord::StatementInvalid) { user.save!(validate: false) }
  end

  test "学生番号が空の人を登録できる（何人でも）" do
    assert build_user(email: "staff1@example.com").save
    assert build_user(email: "staff2@example.com").save
    assert_nil users(:staff).student_id
  end

  test "空文字の学生番号は空として扱う" do
    user = build_user(student_id: "")
    assert user.save
    assert_nil user.reload.student_id
  end

  test "学生番号は後から変えられない" do
    user = users(:president)
    # 入れようとした時点で止まる
    assert_raises(ActiveRecord::ReadonlyAttributeError) { user.student_id = "9999999" }
    assert_raises(ActiveRecord::ReadonlyAttributeError) { user.update(student_id: "9999999") }
    assert_equal "9900001", user.reload.student_id
  end

  test "entra_oid は必須で重複できない" do
    assert_not build_user(entra_oid: nil).valid?
    user = build_user(entra_oid: users(:president).entra_oid)
    assert_not user.valid?
    assert user.errors.of_kind?(:entra_oid, :taken)
    assert_raises(ActiveRecord::RecordNotUnique) { user.save!(validate: false) }
  end

  test "email は必須" do
    assert_not build_user(email: nil).valid?
  end

  test "初回登録では氏名と卒業後に残すかが必須" do
    user = build_user(student_id: "9912345")
    assert user.valid?, "ログイン直後（登録前）は氏名なしで作れる"
    assert_not user.valid?(:registration)
    assert user.errors.of_kind?(:name, :blank)
    assert user.errors.of_kind?(:keep_after_graduation, :inclusion)

    user.name = "架空 花子"
    user.keep_after_graduation = false
    assert user.valid?(:registration)
  end

  test "学生番号のない人の初回登録は氏名だけでよい" do
    user = build_user(student_id: nil, name: "架空 職員")
    assert user.valid?(:registration)
    assert user.registered?
  end

  test "全体の管理者は設定のアドレスの人だけ（DB に印は持たない）" do
    assert users(:super_admin).super_admin?
    assert_not users(:president).super_admin?
    with_auth_config(super_admin_emails: []) do
      assert_not users(:super_admin).super_admin?
    end
  end

  test "登録ずみかどうか" do
    assert users(:president).registered?
    assert_not build_user.registered?
  end

  test "停止中かどうか" do
    user = users(:member)
    assert_not user.suspended?
    user.suspended_at = Time.current
    assert user.suspended?
  end

  test "全体の管理者の印、学部・学科、学年の列は持たない" do
    %w[super_admin faculty department grade].each do |column|
      assert_not_includes User.column_names, column
    end
  end

  test "利用者を消すと所属・入部申請・ブロックが消え、版の作成者と版の中の人のひもは空になる" do
    user = users(:member)
    user.destroy!

    assert_not Membership.exists?(user_id: user.id)
    assert_not JoinRequest.exists?(user_id: user.id)
    assert_nil version_people(:camp_participant_1).reload.user_id
    assert_equal "架空 三子", version_people(:camp_participant_1).name, "写しは残る（匿名にするのは自動処理の役目）"
    assert_nil documents(:alpha_camp_application).reload.autosave_author_id
  end

  test "版の作成者を消しても版は残り、名前の写しも残る" do
    users(:president).destroy!
    version = document_versions(:alpha_camp_application_v1).reload
    assert_nil version.author_id
    assert_equal "架空 一郎", version.author_name
  end
end
