require "test_helper"

# 役員をまとめて入れ替える決まり。API を通した確かめは test/integration/officers_test.rb。
class OfficerChangeTest < ActiveSupport::TestCase
  def change(*entries)
    OfficerChange.new(circles(:alpha), entries.map { |membership, kind| { membership_id: membership.id, kind: kind } })
  end

  test "部長だけ、副部長だけでも通る" do
    assert change([ memberships(:member_alpha), "president" ]).valid?
    assert change([ memberships(:member_alpha), "vice_president" ]).valid?
  end

  test "部長・副部長が0人だと通らない" do
    change = change([ memberships(:member_alpha), "treasurer" ])
    assert_not change.valid?
    assert_equal [ "no_admin" ], change.errors.map(&:code)
  end

  test "入れ替えると、前の役員（その他の役も）はいなくなる" do
    change = change([ memberships(:member_alpha), "president" ])
    assert change.valid?
    officers = change.apply!
    assert_equal [ [ memberships(:member_alpha).id, "president", 2 ] ], officers.map { |o| [ o.membership_id, o.kind, o.position ] }
    assert_equal 1, circles(:alpha).officers.reload.size
  end

  test "ほかのサークルの役員には触らない" do
    beta_officer = Officer.create!(circle: circles(:beta), membership: memberships(:other_circle_member_beta), kind: :president, position: 2)
    change([ memberships(:member_alpha), "president" ]).apply!
    assert Officer.exists?(beta_officer.id)
  end
end
