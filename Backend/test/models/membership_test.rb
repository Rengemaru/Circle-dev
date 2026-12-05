require "test_helper"

class MembershipTest < ActiveSupport::TestCase
  test "架空の所属は正しい" do
    assert memberships(:member_alpha).valid?
  end

  test "最初は入部届がまだ、退部届は対象外" do
    membership = Membership.new(circle: circles(:beta), user: users(:member), joined_at: Time.current)
    assert membership.entry_form_not_yet?
    assert membership.withdrawal_form_not_applicable?
    assert membership.valid?
  end

  test "同じ人が同じサークルに在籍中の行は1つだけ（モデル）" do
    membership = Membership.new(circle: circles(:alpha), user: users(:member), joined_at: Time.current)
    assert_not membership.valid?
    assert membership.errors.of_kind?(:user_id, :taken)
  end

  test "同じ人が同じサークルに在籍中の行は1つだけ（DB）" do
    membership = Membership.new(circle: circles(:alpha), user: users(:member), joined_at: Time.current)
    assert_raises(ActiveRecord::RecordNotUnique) { membership.save!(validate: false) }
  end

  test "退部して入り直すと新しい行ができる" do
    memberships(:member_alpha).update!(withdrawn_at: Time.current, withdrawal_form: :not_yet)
    rejoined = Membership.create!(circle: circles(:alpha), user: users(:member), joined_at: Time.current)
    assert_equal 3, Membership.where(circle: circles(:alpha), user: users(:member)).count
    assert_equal [ rejoined ], Membership.where(circle: circles(:alpha), user: users(:member)).active.to_a
  end

  test "ほかのサークルなら同時に在籍できる" do
    assert Membership.new(circle: circles(:beta), user: users(:member), joined_at: Time.current).valid?
  end

  test "在籍中かどうか" do
    assert memberships(:member_alpha).active?
    assert_not memberships(:member_alpha_withdrawn).active?
  end

  test "入部届の印に知らない値が入らない" do
    membership = memberships(:member_alpha)
    membership.entry_form = "lost"
    assert_not membership.valid?
    assert membership.errors.of_kind?(:entry_form, :inclusion)
  end

  test "退部届の印に知らない値が入らない" do
    membership = memberships(:member_alpha)
    membership.withdrawal_form = "lost"
    assert_not membership.valid?
    assert membership.errors.of_kind?(:withdrawal_form, :inclusion)
  end

  test "受理された日時は必須" do
    assert_not Membership.new(circle: circles(:beta), user: users(:member)).valid?
  end
end
