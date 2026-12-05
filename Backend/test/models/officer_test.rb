require "test_helper"

class OfficerTest < ActiveSupport::TestCase
  test "架空の役員は正しい" do
    assert officers(:alpha_president).valid?
  end

  test "kind に知らない値が入らない" do
    officer = officers(:alpha_other)
    officer.kind = "king"
    assert_not officer.valid?
    assert officer.errors.of_kind?(:kind, :inclusion)
  end

  test "部長と副部長は管理者、それ以外は管理者でない" do
    assert officers(:alpha_president).admin?
    assert officers(:alpha_vice_president).admin?
    assert_not officers(:alpha_other).admin?
  end

  test "所属はサークルと同じでなければならない" do
    officer = Officer.new(circle: circles(:beta), membership: memberships(:member_alpha), kind: :treasurer, position: 3)
    assert_not officer.valid?
    assert officer.errors.of_kind?(:membership, :invalid)
  end

  test "退部した所属は役員にできない" do
    officer = Officer.new(circle: circles(:alpha), membership: memberships(:member_alpha_withdrawn), kind: :treasurer, position: 3)
    assert_not officer.valid?
    assert officer.errors.of_kind?(:membership, :invalid)
  end

  test "役員の人を返す" do
    assert_equal users(:president), officers(:alpha_president).user
  end
end
