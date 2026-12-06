require "test_helper"

# 全体の管理：利用者（/api/v1/admin/users）。権限の表は permissions_test.rb。
class AdminUsersTest < ActionDispatch::IntegrationTest
  OPERATOR = "架空 操作者".freeze

  setup { sign_in_as users(:super_admin) }

  test "一覧は学生番号の順で、電話番号を返さない" do
    api :get, "/api/v1/admin/users"
    assert_response :ok
    ids = json["users"].map { |row| row["student_id"] }
    assert_equal ids.compact.sort, ids.compact
    assert_nil ids.last, "学生番号のない人は最後"
    assert(json["users"].none? { |row| row.key?("phone") }, "電話番号は返さない")
    assert_not_includes response.body, users(:president).phone

    president = json["users"].find { |row| row["id"] == users(:president).id }
    assert_equal [ { "id" => circles(:alpha).id, "name" => circles(:alpha).name, "roles" => [ "president" ] } ], president["circles"]
    assert json["users"].find { |row| row["id"] == users(:super_admin).id }["super_admin"]
  end

  test "一覧は q（氏名・学生番号・メールアドレス）と status で絞れる" do
    api :get, "/api/v1/admin/users", q: "9900003"
    assert_equal [ users(:member).id ], json["users"].map { |row| row["id"] }
    api :get, "/api/v1/admin/users", q: "一郎"
    assert_equal [ users(:president).id ], json["users"].map { |row| row["id"] }
    api :get, "/api/v1/admin/users", status: "suspended"
    assert_equal [ users(:suspended).id ], json["users"].map { |row| row["id"] }
    api :get, "/api/v1/admin/users", status: "gone"
    assert_response :unprocessable_entity
  end

  test "assignable=true で、管理者に指定できる人（学生番号があり停止されていない人）だけに絞れる" do
    api :get, "/api/v1/admin/users", assignable: "true"
    assert_response :ok
    ids = json["users"].map { |row| row["id"] }
    assert_includes ids, users(:unaffiliated).id
    [ :suspended, :super_admin, :staff ].each { |person| assert_not_includes ids, users(person).id, "#{person} は選べない" }
    assert(json["users"].all? { |row| row["student_id"].present? && !row["suspended"] })
    assert_equal ids.size, json["total"], "数も絞った後の数"

    api :get, "/api/v1/admin/users", assignable: "true", q: "七子"
    assert_equal [], json["users"], "停止中の人は q で探しても出ない"
    api :get, "/api/v1/admin/users", assignable: "false"
    assert_includes json["users"].map { |row| row["id"] }, users(:suspended).id, "false なら絞らない"
  end

  test "停止すると、その人は次の操作から 403。理由と名前が記録に残る（電話番号は書かない）" do
    target = users(:member)
    api :post, "/api/v1/admin/users/#{target.id}/suspend", reason: "架空の迷惑行為", operator_name: OPERATOR
    assert_response :ok
    assert json.dig("user", "suspended")
    log = AuditLog.find_by!(action: "suspend_user", target_id: target.id)
    assert_equal [ OPERATOR, "架空の迷惑行為", nil ], [ log.operator_name, log.detail["reason"], log.circle_id ]
    assert_not_includes log.detail.to_json, target.phone

    sign_in_as target
    api :get, "/api/v1/circles/#{circles(:alpha).id}"
    assert_equal [ 403, "suspended" ], [ response.status, error_code ]
  end

  test "再開すると、また使える。名前が記録に残る" do
    target = users(:suspended)
    api :post, "/api/v1/admin/users/#{target.id}/resume", operator_name: OPERATOR
    assert_response :ok
    assert_not json.dig("user", "suspended")
    assert_equal OPERATOR, AuditLog.find_by!(action: "resume_user", target_id: target.id).operator_name

    sign_in_as target
    api :get, "/api/v1/circles"
    assert_response :ok
  end

  test "停止・再開・電話番号の表示で operator_name か理由が空なら 422 で、何も変わらず記録も増えない" do
    target = users(:member)
    assert_no_difference -> { AuditLog.count } do
      api :post, "/api/v1/admin/users/#{target.id}/suspend", reason: "架空の理由"
      assert_equal [ 422, [ "operator_name" ] ], [ response.status, error_fields ]
      api :post, "/api/v1/admin/users/#{target.id}/suspend", operator_name: OPERATOR
      assert_equal [ 422, [ "reason" ] ], [ response.status, error_fields ]
      api :post, "/api/v1/admin/users/#{target.id}/suspend"
      assert_equal %w[operator_name reason], error_fields
      api :post, "/api/v1/admin/users/#{users(:suspended).id}/resume", operator_name: " "
      assert_equal [ 422, [ "blank" ] ], [ response.status, error_detail_codes ]
      api :post, "/api/v1/admin/users/#{target.id}/phone_views", reason: "架空の理由", operator_name: ""
      assert_equal [ 422, [ "blank" ] ], [ response.status, error_detail_codes ]
      assert_not_includes response.body, target.phone
    end
    assert_not target.reload.suspended?
    assert users(:suspended).reload.suspended?
  end

  test "すでに停止中の人を停止・停止していない人を再開すると 409。ない人は 404" do
    api :post, "/api/v1/admin/users/#{users(:suspended).id}/suspend", reason: "架空の理由", operator_name: OPERATOR
    assert_equal [ 409, "already_suspended" ], [ response.status, error_code ]
    api :post, "/api/v1/admin/users/#{users(:member).id}/resume", operator_name: OPERATOR
    assert_equal [ 409, "not_suspended" ], [ response.status, error_code ]
    api :post, "/api/v1/admin/users/00000000-0000-0000-0000-000000000000/resume", operator_name: OPERATOR
    assert_response :not_found
  end

  test "全体の管理者のアカウントは停止できない" do
    api :post, "/api/v1/admin/users/#{users(:super_admin).id}/suspend", reason: "架空の理由", operator_name: OPERATOR
    assert_equal [ 422, "super_admin" ], [ response.status, error_code ]
    assert_not users(:super_admin).reload.suspended?
  end

  test "電話番号の表示：理由と名前を送ると番号が返り、誰の番号を・何の理由で見たかが記録に残る（番号は書かない）" do
    target = users(:member)
    assert_difference -> { AuditLog.where(action: "view_phone").count } => 1 do
      api :post, "/api/v1/admin/users/#{target.id}/phone_views", reason: "架空の緊急の連絡", operator_name: OPERATOR
    end
    assert_response :ok
    assert_equal [ target.phone, target.id ], [ json["phone"], json.dig("user", "id") ]
    log = AuditLog.where(action: "view_phone").order(:created_at).last
    assert_equal [ target.id, "User", OPERATOR, "架空の緊急の連絡", users(:super_admin).id ],
                 [ log.target_id, log.target_type, log.operator_name, log.detail["reason"], log.actor_id ]
    assert_not_includes log.detail.to_json, target.phone
  end

  test "電話番号の記録は、サークルの管理者の記録には出ない" do
    api :post, "/api/v1/admin/users/#{users(:member).id}/phone_views", reason: "架空の理由", operator_name: OPERATOR
    sign_in_as users(:president)
    api :get, "/api/v1/circles/#{circles(:alpha).id}/audit_logs"
    assert(json["audit_logs"].none? { |row| row["action"] == "view_phone" })
  end

  private

  def error_fields = json.dig("error", "details").map { |row| row["field"] }
end
