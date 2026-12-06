require "test_helper"

# 全体の管理：サークル（/api/v1/admin/circles）。権限の表は permissions_test.rb。
class AdminCirclesTest < ActionDispatch::IntegrationTest
  OPERATOR = "架空 操作者".freeze

  setup { sign_in_as users(:super_admin) }

  test "一覧は名前の順。部員の数と今の管理者が付く" do
    api :get, "/api/v1/admin/circles"
    assert_response :ok
    names = json["circles"].map { |row| row["name"] }
    assert_equal names.sort, names
    alpha = json["circles"].find { |row| row["id"] == circles(:alpha).id }
    assert_equal 3, alpha["member_count"]
    assert alpha["has_admin"]
    assert_equal [ users(:president).id, users(:vice_president).id ].sort, alpha["admins"].map { |row| row.dig("user", "id") }.sort
    assert_not alpha["admins"].first["user"].key?("phone"), "電話番号は返さない"
    gamma = json["circles"].find { |row| row["id"] == circles(:gamma).id }
    assert_equal [ 0, false ], [ gamma["member_count"], gamma["has_admin"] ]
  end

  test "一覧の officers に、会計・その他も含めた役員の並び全部が並び順で付く（管理者の指定の画面が1回で読める）" do
    membership = Membership.create!(circle: circles(:alpha), user: users(:unaffiliated), joined_at: Time.current)
    Officer.create!(circle: circles(:alpha), membership: membership, kind: :treasurer, position: 5)
    api :get, "/api/v1/admin/circles"
    alpha = json["circles"].find { |row| row["id"] == circles(:alpha).id }
    assert_equal [ [ "president", 1, users(:president).id ], [ "vice_president", 2, users(:vice_president).id ],
                   [ "treasurer", 5, users(:unaffiliated).id ], [ "other", 6, users(:member).id ] ],
                 alpha["officers"].map { |row| [ row["kind"], row["position"], row.dig("user", "id") ] }
    assert_equal [ "広報", officers(:alpha_other).membership_id ], alpha["officers"].last.values_at("title", "membership_id")
    assert(alpha["officers"].none? { |row| row["user"].key?("phone") }, "電話番号は返さない")
    gamma = json["circles"].find { |row| row["id"] == circles(:gamma).id }
    assert_equal [], gamma["officers"]
  end

  test "一覧は q（名前の一部）と status で絞れる" do
    api :get, "/api/v1/admin/circles", status: "inactive"
    assert_equal [ circles(:dormant).id ], json["circles"].map { |row| row["id"] }
    api :get, "/api/v1/admin/circles", q: "サークルB"
    assert_equal [ circles(:beta).id ], json["circles"].map { |row| row["id"] }
    api :get, "/api/v1/admin/circles", status: "closed"
    assert_response :unprocessable_entity
  end

  test "サークルを作ると、活動中で部員0人のサークルができ、記録に残る" do
    assert_difference -> { Circle.count } => 1, -> { AuditLog.where(action: "create_circle").count } => 1 do
      api :post, "/api/v1/admin/circles", name: "架空サークルE", short_name: "架空E", room_number: "E-101"
    end
    assert_response :created
    assert_equal [ "架空サークルE", "active", 0, false ], json["circle"].values_at("name", "status", "member_count", "has_admin")
    log = AuditLog.order(:created_at).last
    assert_equal [ json.dig("circle", "id"), users(:super_admin).id ], [ log.circle_id, log.actor_id ]
  end

  test "団体名が空・同じ名前のサークルがある・略称が長すぎるときは 422（理由は日本語）" do
    api :post, "/api/v1/admin/circles", name: ""
    assert_response :unprocessable_entity
    assert_equal [ "name", "blank", "団体名を入力してください" ], json.dig("error", "details", 0).values_at("field", "code", "message")

    api :post, "/api/v1/admin/circles", name: circles(:alpha).name
    assert_equal [ 422, [ "taken" ] ], [ response.status, error_detail_codes ]

    api :post, "/api/v1/admin/circles", name: "架空サークルF", short_name: "あ" * 11
    assert_equal [ 422, [ "too_long" ] ], [ response.status, error_detail_codes ]
  end

  test "止める・再開するは記録に操作した人の名前が残る" do
    beta = circles(:beta)
    api :patch, "/api/v1/admin/circles/#{beta.id}", status: "inactive", operator_name: OPERATOR
    assert_response :ok
    assert_equal "inactive", json.dig("circle", "status")
    assert beta.reload.inactive?
    log = AuditLog.find_by!(action: "suspend_circle", circle: beta)
    assert_equal [ OPERATOR, users(:super_admin).id ], [ log.operator_name, log.actor_id ]

    api :patch, "/api/v1/admin/circles/#{beta.id}", status: "active", operator_name: OPERATOR
    assert_response :ok
    assert beta.reload.active?
    assert_equal OPERATOR, AuditLog.find_by!(action: "resume_circle", circle: beta).operator_name
  end

  test "止める・再開するで operator_name が空なら 422 で、何も変わらない" do
    beta = circles(:beta)
    [ nil, "", "   " ].each do |name|
      assert_no_difference -> { AuditLog.count } do
        api :patch, "/api/v1/admin/circles/#{beta.id}", status: "inactive", operator_name: name
      end
      assert_equal [ 422, [ "blank" ] ], [ response.status, error_detail_codes ]
      assert_equal "operator_name", json.dig("error", "details", 0, "field")
    end
    assert beta.reload.active?

    api :patch, "/api/v1/admin/circles/#{beta.id}", status: "inactive", operator_name: "あ" * 51
    assert_equal [ 422, [ "too_long" ] ], [ response.status, error_detail_codes ]
  end

  test "同じ状態にしようとしたら 409。status がおかしければ 422。ないサークルは 404" do
    api :patch, "/api/v1/admin/circles/#{circles(:dormant).id}", status: "inactive", operator_name: OPERATOR
    assert_equal [ 409, "status_unchanged" ], [ response.status, error_code ]
    api :patch, "/api/v1/admin/circles/#{circles(:beta).id}", status: "closed", operator_name: OPERATOR
    assert_response :unprocessable_entity
    api :patch, "/api/v1/admin/circles/00000000-0000-0000-0000-000000000000", status: "inactive", operator_name: OPERATOR
    assert_response :not_found
  end

  test "管理者の指定：部員でない人は同時に部員になり（入部届はまだ）、申請中の申請は受理になる" do
    beta = circles(:beta)
    request = JoinRequest.create!(circle: beta, user: users(:unaffiliated), status: :pending)
    api :put, "/api/v1/admin/circles/#{beta.id}/officers",
        officers: [ { user_id: users(:unaffiliated).id, kind: "president" }, { user_id: users(:other_circle_member).id, kind: "vice_president" } ],
        operator_name: OPERATOR
    assert_response :ok, response.body
    assert_equal %w[president vice_president], json["officers"].map { |row| row["kind"] }

    membership = beta.memberships.active.find_by!(user: users(:unaffiliated))
    assert membership.entry_form_not_yet?
    assert_equal [ "accepted", users(:super_admin).id ], [ request.reload.status, request.decided_by_id ]
    assert_equal 1, beta.memberships.active.where(user: users(:other_circle_member)).count, "もう部員の人は、部員の行を増やさない"

    log = AuditLog.find_by!(action: "assign_officers", circle: beta)
    assert_equal OPERATOR, log.operator_name
    assert_equal [ membership.id ], log.detail["added_membership_ids"]
    assert_equal 2, log.detail["after"].size

    # 指定された人は、次の操作からそのサークルの管理者
    sign_in_as users(:unaffiliated)
    api :get, "/api/v1/circles/#{beta.id}/members"
    assert_response :ok
  end

  test "管理者の指定：決まりに合わなければ 422 で、部員も役員も増えない" do
    gamma = circles(:gamma)
    cases = [
      [ [ { user_id: users(:unaffiliated).id, kind: "treasurer" } ], "no_admin" ],
      [ [ { user_id: users(:unaffiliated).id, kind: "president" }, { user_id: users(:member).id, kind: "president" } ], "too_many_presidents" ],
      [ [ { user_id: users(:staff).id, kind: "president" } ], "student_id_required" ],
      [ [ { user_id: users(:suspended).id, kind: "president" } ], "suspended" ],
      [ [ { user_id: "00000000-0000-0000-0000-000000000000", kind: "president" } ], "not_found" ],
      [ [ { user_id: users(:unaffiliated).id, kind: "advisor" } ], "invalid_kind" ]
    ]
    cases.each do |officers, code|
      assert_no_difference -> { Membership.count + Officer.count + AuditLog.count } do
        api :put, "/api/v1/admin/circles/#{gamma.id}/officers", officers: officers, operator_name: OPERATOR
      end
      assert_response :unprocessable_entity, code
      assert_includes error_detail_codes, code
    end
  end

  test "管理者の指定で operator_name が空なら 422" do
    assert_no_difference -> { Membership.count + Officer.count } do
      api :put, "/api/v1/admin/circles/#{circles(:gamma).id}/officers", officers: [ { user_id: users(:unaffiliated).id, kind: "president" } ]
    end
    assert_equal [ 422, [ "blank" ] ], [ response.status, error_detail_codes ]
  end
end
