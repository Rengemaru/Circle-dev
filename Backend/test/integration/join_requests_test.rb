require "test_helper"

# サークルの一覧（GET /circles?q=）と入部申請。
class JoinRequestsTest < ActionDispatch::IntegrationTest
  def alpha = circles(:alpha)
  def gamma = circles(:gamma)

  # ---- サークルの一覧 ----

  test "サークルの一覧は名前だけ。活動中のサークルを名前の順に返し、総件数が付く" do
    sign_in_as users(:unaffiliated)
    get "/api/v1/circles"
    assert_response :ok
    assert_equal %w[架空サークルA 架空サークルB 架空サークルC], json["circles"].map { |circle| circle["name"] }
    assert_equal %w[id name], json["circles"].first.keys.sort
    assert_equal 3, json["total"]
    assert_equal 1, json["page"]
  end

  test "q で名前の一部から探せる。% は文字として扱う" do
    sign_in_as users(:unaffiliated)
    get "/api/v1/circles", params: { q: "ルB" }
    assert_equal [ "架空サークルB" ], json["circles"].map { |circle| circle["name"] }

    get "/api/v1/circles", params: { q: "%" }
    assert_equal [], json["circles"]
  end

  test "一覧は page と per で区切れる" do
    sign_in_as users(:unaffiliated)
    get "/api/v1/circles", params: { page: 2, per: 2 }
    assert_equal [ "架空サークルC" ], json["circles"].map { |circle| circle["name"] }
    assert_equal({ "page" => 2, "per" => 2, "total" => 3 }, json.slice("page", "per", "total"))
  end

  # ---- 入部申請する ----

  test "入部申請すると申請中になり、GET /me に出る" do
    sign_in_as users(:unaffiliated)
    assert_difference("JoinRequest.count", 1) { api :post, "/api/v1/circles/#{gamma.id}/join_requests" }
    assert_response :created
    assert_equal "pending", json.dig("join_request", "status")
    assert_equal "架空サークルC", json.dig("join_request", "circle_name")

    get "/api/v1/me"
    assert_equal [ gamma.id ], json["join_requests"].map { |request| request["circle_id"] }
  end

  test "学生番号のない人（教職員など）は入部申請できない（403）" do
    sign_in_as users(:staff)
    assert_no_difference("JoinRequest.count") { api :post, "/api/v1/circles/#{gamma.id}/join_requests" }
    assert_response :forbidden
    assert_equal "student_id_required", error_code
  end

  test "初回登録の前は入部申請できない（403）" do
    sign_in_as User.create!(entra_oid: "join-test-1", email: "h9912347@example.com", student_id: "9912347")
    api :post, "/api/v1/circles/#{gamma.id}/join_requests"
    assert_response :forbidden
    assert_equal "not_registered", error_code
  end

  test "すでに部員のサークルと、申請中のサークルには申請できない（409）" do
    sign_in_as users(:member)
    api :post, "/api/v1/circles/#{alpha.id}/join_requests"
    assert_response :conflict
    assert_equal "already_member", error_code

    sign_in_as users(:other_circle_member) # alpha に申請中
    api :post, "/api/v1/circles/#{alpha.id}/join_requests"
    assert_response :conflict
    assert_equal "already_requested", error_code
  end

  test "ないサークルには申請できない（404）。止まっているサークルは 403（circle_suspended）" do
    sign_in_as users(:unaffiliated)
    api :post, "/api/v1/circles/#{SecureRandom.uuid}/join_requests"
    assert_response :not_found
    api :post, "/api/v1/circles/not-a-uuid/join_requests"
    assert_response :not_found
    assert_no_difference -> { JoinRequest.count } do
      api :post, "/api/v1/circles/#{circles(:dormant).id}/join_requests"
    end
    assert_response :forbidden
    assert_equal "circle_suspended", error_code
  end

  # ---- ブロック中の人の申請 ----

  test "ブロック中の人の申請は受け付けたように返り、本人には申請中と見え、管理者の一覧と件数には出ない" do
    blocked = users(:unaffiliated)
    CircleBlock.create!(circle: alpha, user: blocked, blocked_by: users(:president))

    sign_in_as blocked
    api :post, "/api/v1/circles/#{alpha.id}/join_requests"
    assert_response :created, "ブロックされていない人と同じ返事"
    assert_equal "pending", json.dig("join_request", "status")
    request_id = json.dig("join_request", "id")

    get "/api/v1/me"
    assert_includes json["join_requests"].map { |request| request["id"] }, request_id, "本人には申請中と見える"

    # もう一度申請したときも、ブロックされていない人と同じ（申請中なので 409）
    api :post, "/api/v1/circles/#{alpha.id}/join_requests"
    assert_response :conflict
    assert_equal "already_requested", error_code

    sign_in_as users(:president)
    get "/api/v1/circles/#{alpha.id}/join_requests"
    assert_not_includes json["join_requests"].map { |request| request["id"] }, request_id, "管理者の一覧に出ない"
    assert_equal 1, json["total"], "件数にも入らない（申請中は other_to_alpha の1件だけ）"

    get "/api/v1/circles/#{alpha.id}/join_requests", params: { status: "all" }
    assert_not_includes json["join_requests"].map { |request| request["id"] }, request_id

    # 管理者が番号を知っていても、受理・却下・削除はできない（ないものとして扱う）
    api :post, "/api/v1/join_requests/#{request_id}/accept"
    assert_response :not_found
    api :post, "/api/v1/join_requests/#{request_id}/reject"
    assert_response :not_found
    api :delete, "/api/v1/join_requests/#{request_id}"
    assert_response :not_found
    assert JoinRequest.find(request_id).pending?
  end

  # ---- 管理者の一覧 ----

  test "入部申請の一覧は申請中だけ。学生番号と氏名が付き、電話番号は付かない" do
    sign_in_as users(:president)
    get "/api/v1/circles/#{alpha.id}/join_requests"
    assert_response :ok
    assert_equal [ join_requests(:other_to_alpha).id ], json["join_requests"].map { |request| request["id"] }
    request = json["join_requests"].first
    assert_equal({ "id" => users(:other_circle_member).id, "student_id" => "9900004", "name" => "架空 四郎" }, request["user"])
    assert_equal 1, request["attempt"]
    assert_no_match(/000-0000/, response.body)
  end

  test "status で絞れる。知らない値は 422" do
    sign_in_as users(:president)
    get "/api/v1/circles/#{alpha.id}/join_requests", params: { status: "accepted" }
    assert_equal [ join_requests(:member_to_alpha).id ], json["join_requests"].map { |request| request["id"] }
    assert_equal "架空 一郎", json["join_requests"].first["decided_by_name"]

    get "/api/v1/circles/#{alpha.id}/join_requests", params: { status: "all" }
    assert_equal 2, json["total"]

    get "/api/v1/circles/#{alpha.id}/join_requests", params: { status: "unknown" }
    assert_response :unprocessable_entity
  end

  test "同じ人からの2回目以降の申請は、何回目かが分かる。履歴を消すと数え直される" do
    applicant = users(:unaffiliated)
    first = JoinRequest.create!(circle: alpha, user: applicant, status: :rejected, decided_by: users(:president),
                                decided_at: 10.days.ago, created_at: 11.days.ago)
    second = JoinRequest.create!(circle: alpha, user: applicant, status: :pending, created_at: 1.day.ago)

    sign_in_as users(:president)
    get "/api/v1/circles/#{alpha.id}/join_requests"
    assert_equal 2, json["join_requests"].find { |request| request["id"] == second.id }["attempt"]

    api :delete, "/api/v1/join_requests/#{first.id}"
    assert_response :no_content
    get "/api/v1/circles/#{alpha.id}/join_requests"
    assert_equal 1, json["join_requests"].find { |request| request["id"] == second.id }["attempt"]
  end

  # ---- 受理・却下・履歴を消す ----

  test "受理すると部員になり、入部届がまだの印が付く" do
    request = join_requests(:other_to_alpha)
    sign_in_as users(:president)
    assert_difference("Membership.count", 1) { api :post, "/api/v1/join_requests/#{request.id}/accept" }
    assert_response :ok
    assert_equal "accepted", json.dig("join_request", "status")

    membership = Membership.find(json["membership_id"])
    assert membership.active?
    assert_equal alpha, membership.circle
    assert_equal users(:other_circle_member), membership.user
    assert membership.entry_form_not_yet?
    assert membership.withdrawal_form_not_applicable?
    assert_equal users(:president), request.reload.decided_by
    assert request.decided_at.present?

    sign_in_as users(:other_circle_member)
    get "/api/v1/circles/#{alpha.id}"
    assert_response :ok, "受理された人は、すぐ部員として扱われる"
  end

  test "却下すると却下になり、部員にはならない。却下の履歴は残る" do
    request = join_requests(:other_to_alpha)
    sign_in_as users(:president)
    assert_no_difference("Membership.count") { api :post, "/api/v1/join_requests/#{request.id}/reject" }
    assert_response :ok
    assert_equal "rejected", json.dig("join_request", "status")
    assert request.reload.rejected?
  end

  test "受理か却下が済んだ申請は、もう一度決められない（409）" do
    request = join_requests(:other_to_alpha)
    sign_in_as users(:president)
    api :post, "/api/v1/join_requests/#{request.id}/reject"
    api :post, "/api/v1/join_requests/#{request.id}/accept"
    assert_response :conflict
    assert_equal "already_decided", error_code
    api :post, "/api/v1/join_requests/#{request.id}/reject"
    assert_response :conflict
  end

  test "すでに部員の人の申請は受理できない（409）" do
    request = join_requests(:other_to_alpha)
    Membership.create!(circle: alpha, user: request.user, joined_at: Time.current)
    sign_in_as users(:president)
    assert_no_difference("Membership.count") { api :post, "/api/v1/join_requests/#{request.id}/accept" }
    assert_response :conflict
    assert_equal "already_member", error_code
    assert request.reload.pending?
  end

  test "申請中の申請は消せない（409）。済んだ申請は消せる" do
    sign_in_as users(:president)
    api :delete, "/api/v1/join_requests/#{join_requests(:other_to_alpha).id}"
    assert_response :conflict
    assert_equal "pending_request", error_code

    assert_difference("JoinRequest.count", -1) { api :delete, "/api/v1/join_requests/#{join_requests(:member_to_alpha).id}" }
    assert_response :no_content
  end
end
