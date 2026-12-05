require "test_helper"

class JoinRequestTest < ActiveSupport::TestCase
  test "架空の入部申請は正しい" do
    assert join_requests(:other_to_alpha).valid?
  end

  test "最初は申請中" do
    request = JoinRequest.new(circle: circles(:beta), user: users(:member))
    assert request.pending?
    assert request.valid?
  end

  test "status に知らない値が入らない" do
    request = join_requests(:other_to_alpha)
    request.status = "cancelled"
    assert_not request.valid?
    assert request.errors.of_kind?(:status, :inclusion)
  end

  test "決めた人は空でもよい（アカウントが消えたとき）" do
    request = join_requests(:member_to_alpha)
    request.decided_by = nil
    assert request.valid?
  end

  test "同じ人から同じサークルへの過去の行を数えられる（却下も残す）" do
    circle = circles(:alpha)
    user = users(:other_circle_member)
    join_requests(:other_to_alpha).update!(status: :rejected, decided_by: users(:president), decided_at: Time.current)
    JoinRequest.create!(circle:, user:)
    assert_equal 2, JoinRequest.where(circle:, user:).count
    assert_equal 1, JoinRequest.where(circle:, user:).rejected.count
  end
end
