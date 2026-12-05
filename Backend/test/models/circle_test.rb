require "test_helper"

class CircleTest < ActiveSupport::TestCase
  test "架空のサークルは正しい" do
    assert circles(:alpha).valid?
  end

  test "団体名は必須" do
    assert_not Circle.new(name: "").valid?
  end

  test "同じ名前のサークルは作れない" do
    circle = Circle.new(name: circles(:alpha).name)
    assert_not circle.valid?
    assert circle.errors.of_kind?(:name, :taken)
  end

  test "部室番号は空でもよい" do
    assert Circle.new(name: "架空サークルZ").valid?
  end

  test "略称は空でもよく、10字まで" do
    assert Circle.new(name: "架空サークルZ", short_name: "").valid?
    assert Circle.new(name: "架空サークルZ", short_name: "架" * 10).valid?

    circle = Circle.new(name: "架空サークルZ", short_name: "架" * 11)
    assert_not circle.valid?
    assert circle.errors.of_kind?(:short_name, :too_long)
  end

  test "最初は活動中" do
    assert Circle.new(name: "架空サークルZ").active?
  end

  test "status に知らない値が入らない" do
    circle = circles(:alpha)
    circle.status = "deleted"
    assert_not circle.valid?
    assert circle.errors.of_kind?(:status, :inclusion)
  end

  test "管理者（部長・副部長）の役員だけを返す" do
    assert_equal [ officers(:alpha_president), officers(:alpha_vice_president) ].sort_by(&:id),
                 circles(:alpha).officers.admins.sort_by(&:id)
    assert_empty circles(:beta).officers.admins
  end

  test "在籍中の所属だけを返す" do
    active = circles(:alpha).memberships.active
    assert_includes active, memberships(:member_alpha)
    assert_not_includes active, memberships(:member_alpha_withdrawn)
  end
end
