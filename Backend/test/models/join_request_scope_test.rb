require "test_helper"

# ブロック中の人の申請を、管理者から隠す決まり（JoinRequest.visible_to_admins）。
class JoinRequestScopeTest < ActiveSupport::TestCase
  test "ブロック中の人の申請中の申請だけが隠れる" do
    alpha = circles(:alpha)
    pending = join_requests(:other_to_alpha)
    assert_includes JoinRequest.visible_to_admins, pending

    CircleBlock.create!(circle: alpha, user: pending.user)
    assert_not_includes JoinRequest.visible_to_admins, pending
    assert_includes JoinRequest.hidden_by_block, pending
    assert_includes JoinRequest.visible_to_admins, join_requests(:member_to_alpha)
  end

  test "ほかのサークルでのブロックでは隠れない" do
    pending = join_requests(:other_to_alpha)
    CircleBlock.create!(circle: circles(:gamma), user: pending.user)
    assert_includes JoinRequest.visible_to_admins, pending
  end

  test "ブロック中でも、済んだ申請（履歴）は隠れない" do
    decided = join_requests(:member_to_alpha)
    CircleBlock.create!(circle: decided.circle, user: decided.user)
    assert_includes JoinRequest.visible_to_admins, decided
  end
end
