require "test_helper"

# サークルごとのブロック。
class BlocksTest < ActionDispatch::IntegrationTest
  def alpha = circles(:alpha)

  test "ブロックの一覧。学生番号と氏名、誰がブロックしたかが付く" do
    sign_in_as users(:president)
    get "/api/v1/circles/#{alpha.id}/blocks"
    assert_response :ok
    assert_equal 1, json["total"]
    block = json["blocks"].first
    assert_equal circle_blocks(:staff_blocked_by_alpha).id, block["id"]
    assert_equal "架空 職員", block.dig("user", "name")
    assert_equal "架空 一郎", block["blocked_by_name"]
  end

  test "ブロックすると、その人の申請中の申請が管理者の一覧から消える（申請そのものは残る）" do
    request = join_requests(:other_to_alpha)
    sign_in_as users(:president)
    assert_difference("CircleBlock.count", 1) { api :post, "/api/v1/circles/#{alpha.id}/blocks", user_id: request.user_id }
    assert_response :created
    assert_equal request.user_id, json.dig("block", "user", "id")
    assert_equal users(:president), CircleBlock.find(json.dig("block", "id")).blocked_by

    get "/api/v1/circles/#{alpha.id}/join_requests"
    assert_equal [], json["join_requests"]
    assert_equal 0, json["total"]
    assert request.reload.pending?, "本人には申請中のまま見える"
  end

  test "ブロックはサークルごと。ほかのサークルには効かない" do
    sign_in_as users(:president)
    api :post, "/api/v1/circles/#{alpha.id}/blocks", user_id: users(:unaffiliated).id
    assert_response :created
    assert_not CircleBlock.exists?(circle: circles(:beta), user: users(:unaffiliated))
  end

  test "同じ人を2回ブロックすると 409" do
    sign_in_as users(:president)
    api :post, "/api/v1/circles/#{alpha.id}/blocks", user_id: users(:staff).id
    assert_response :conflict
    assert_equal "already_blocked", error_code
  end

  test "いない人と、在籍中の部員はブロックできない（422）" do
    sign_in_as users(:president)
    api :post, "/api/v1/circles/#{alpha.id}/blocks", user_id: SecureRandom.uuid
    assert_response :unprocessable_entity
    assert_equal [ "not_found" ], error_detail_codes

    api :post, "/api/v1/circles/#{alpha.id}/blocks"
    assert_response :unprocessable_entity

    api :post, "/api/v1/circles/#{alpha.id}/blocks", user_id: users(:member).id
    assert_response :unprocessable_entity
    assert_equal [ "is_member" ], error_detail_codes
  end

  test "ほかのサークルのブロックは外せない（404）" do
    block = CircleBlock.create!(circle: circles(:beta), user: users(:unaffiliated))
    sign_in_as users(:president)
    assert_no_difference("CircleBlock.count") { api :delete, "/api/v1/blocks/#{block.id}" }
    assert_response :not_found
  end

  test "ブロックを外すと、隠れていた申請が管理者の一覧に出る" do
    blocked = users(:unaffiliated)
    block = CircleBlock.create!(circle: alpha, user: blocked, blocked_by: users(:president))
    request = JoinRequest.create!(circle: alpha, user: blocked, status: :pending)

    sign_in_as users(:president)
    api :delete, "/api/v1/blocks/#{block.id}"
    assert_response :no_content
    get "/api/v1/circles/#{alpha.id}/join_requests"
    assert_includes json["join_requests"].map { |r| r["id"] }, request.id
  end
end
