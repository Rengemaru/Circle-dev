require "test_helper"

# 部員の一覧、退部、届の印。
class MembersTest < ActionDispatch::IntegrationTest
  def alpha = circles(:alpha)

  test "部員の一覧は在籍中の人を学生番号の順に返す。役と届の印が付く" do
    sign_in_as users(:president)
    get "/api/v1/circles/#{alpha.id}/members"
    assert_response :ok
    assert_equal %w[9900001 9900002 9900003], json["members"].map { |member| member.dig("user", "student_id") }
    assert_equal 3, json["total"]

    president, _vice, member = json["members"]
    assert_equal [ "president" ], president["roles"]
    assert_equal "submitted", president["entry_form"]
    assert_equal memberships(:member_alpha).id, member["membership_id"]
    assert_equal "not_yet", member["entry_form"]
    assert_equal "not_applicable", member["withdrawal_form"]
    assert_nil member["withdrawn_at"]
  end

  test "部員の一覧に電話番号とメールアドレスを返さない" do
    sign_in_as users(:president)
    [ "/api/v1/circles/#{alpha.id}/members", "/api/v1/circles/#{alpha.id}/members?withdrawn=true" ].each do |path|
      get path
      assert_no_match(/000-0000/, response.body, path)
      assert_no_match(/phone/, response.body, path)
      assert_no_match(/example\.com/, response.body, path)
      json["members"].each { |member| assert_equal %w[id name student_id], member["user"].keys.sort }
    end
  end

  test "?withdrawn=true で退部した人が返る" do
    sign_in_as users(:president)
    get "/api/v1/circles/#{alpha.id}/members", params: { withdrawn: true }
    assert_equal [ memberships(:member_alpha_withdrawn).id ], json["members"].map { |member| member["membership_id"] }
    assert json["members"].first["withdrawn_at"].present?
    assert_equal "submitted", json["members"].first["withdrawal_form"]
  end

  test "日時は ISO 8601 で返る" do
    sign_in_as users(:president)
    get "/api/v1/circles/#{alpha.id}/members"
    assert_nothing_raised { Time.iso8601(json["members"].first["joined_at"]) }
  end

  test "退部にすると部員から外れ、退部届がまだの印が付く" do
    membership = memberships(:member_alpha)
    sign_in_as users(:president)
    api :post, "/api/v1/memberships/#{membership.id}/withdraw"
    assert_response :ok
    assert json.dig("membership", "withdrawn_at").present?
    assert_equal "not_yet", json.dig("membership", "withdrawal_form")
    assert_not membership.reload.active?

    get "/api/v1/circles/#{alpha.id}/members"
    assert_not_includes json["members"].map { |member| member["membership_id"] }, membership.id

    sign_in_as users(:member)
    get "/api/v1/circles/#{alpha.id}"
    assert_response :not_found, "退部した人は、次の操作から部員として扱われない"
    get "/api/v1/me"
    assert_equal [], json["circles"]
  end

  test "役員だった人を退部にすると、役員からも外れ、管理者の操作ができなくなる" do
    sign_in_as users(:president)
    api :post, "/api/v1/memberships/#{memberships(:vice_president_alpha).id}/withdraw"
    assert_response :ok
    assert_not Officer.exists?(membership: memberships(:vice_president_alpha))

    sign_in_as users(:vice_president)
    get "/api/v1/circles/#{alpha.id}/members"
    assert_response :not_found
  end

  test "退部ずみの人をもう一度退部にはできない（409）" do
    sign_in_as users(:president)
    api :post, "/api/v1/memberships/#{memberships(:member_alpha_withdrawn).id}/withdraw"
    assert_response :conflict
    assert_equal "already_withdrawn", error_code
  end

  test "ほかのサークルの部員は退部にできない（404）" do
    sign_in_as users(:president)
    api :post, "/api/v1/memberships/#{memberships(:other_circle_member_beta).id}/withdraw"
    assert_response :not_found
    assert memberships(:other_circle_member_beta).reload.active?
  end

  test "選んだ人の入部届を、まとめて提出ずみにできる" do
    ids = [ memberships(:member_alpha).id, memberships(:president_alpha).id ]
    sign_in_as users(:president)
    api :post, "/api/v1/circles/#{alpha.id}/memberships/mark_submitted", form: "entry", membership_ids: ids
    assert_response :ok
    assert_equal ids.sort, json["memberships"].map { |membership| membership["membership_id"] }.sort
    assert memberships(:member_alpha).reload.entry_form_submitted?
  end

  test "退部した人の退部届を、まとめて提出ずみにできる。在籍中の人が入っていたら何も変えない（422）" do
    withdrawn = memberships(:member_alpha_withdrawn)
    withdrawn.update!(withdrawal_form: :not_yet)
    sign_in_as users(:president)

    api :post, "/api/v1/circles/#{alpha.id}/memberships/mark_submitted", form: "withdrawal",
                                                                         membership_ids: [ withdrawn.id, memberships(:member_alpha).id ]
    assert_response :unprocessable_entity
    assert_equal [ "not_withdrawn" ], error_detail_codes
    assert withdrawn.reload.withdrawal_form_not_yet?

    api :post, "/api/v1/circles/#{alpha.id}/memberships/mark_submitted", form: "withdrawal", membership_ids: [ withdrawn.id ]
    assert_response :ok
    assert withdrawn.reload.withdrawal_form_submitted?
  end

  test "ほかのサークルの人が混ざっていたら、何も変えない（422）。form と人の指定がないのも 422" do
    sign_in_as users(:president)
    path = "/api/v1/circles/#{alpha.id}/memberships/mark_submitted"

    api :post, path, form: "entry", membership_ids: [ memberships(:member_alpha).id, memberships(:other_circle_member_beta).id ]
    assert_response :unprocessable_entity
    assert_equal [ "not_found" ], error_detail_codes
    assert memberships(:member_alpha).reload.entry_form_not_yet?
    assert memberships(:other_circle_member_beta).reload.entry_form_listed?

    api :post, path, form: "other", membership_ids: [ memberships(:member_alpha).id ]
    assert_response :unprocessable_entity
    api :post, path, form: "entry", membership_ids: []
    assert_response :unprocessable_entity
    api :post, path, form: "entry"
    assert_response :unprocessable_entity
  end

  test "退部して入り直すと、新しい所属の行ができる" do
    membership = memberships(:member_alpha)
    sign_in_as users(:president)
    api :post, "/api/v1/memberships/#{membership.id}/withdraw"
    assert_response :ok

    sign_in_as users(:member)
    api :post, "/api/v1/circles/#{alpha.id}/join_requests"
    assert_response :created
    request_id = json.dig("join_request", "id")

    sign_in_as users(:president)
    api :post, "/api/v1/join_requests/#{request_id}/accept"
    assert_response :ok
    assert_not_equal membership.id, json["membership_id"]
    assert_equal 3, Membership.where(circle: alpha, user: users(:member)).count, "前の2行は残り、新しい行が1つ増える"
  end
end
