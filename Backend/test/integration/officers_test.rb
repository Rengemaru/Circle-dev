require "test_helper"

# 役員の一覧と、まとめて入れ替える操作（PUT /circles/:circle_id/officers）。
class OfficersTest < ActionDispatch::IntegrationTest
  def alpha = circles(:alpha)
  def path = "/api/v1/circles/#{alpha.id}/officers"
  def president = memberships(:president_alpha)
  def vice = memberships(:vice_president_alpha)
  def member = memberships(:member_alpha)

  def replace(*officers)
    api :put, path, officers: officers.map { |membership, kind| { membership_id: membership.id, kind: kind } }
  end

  test "役員の一覧。学生番号と氏名が付き、電話番号は付かない" do
    sign_in_as users(:president)
    get path
    assert_response :ok
    assert_equal %w[president vice_president other], json["officers"].map { |officer| officer["kind"] }
    assert_equal "架空 一郎", json["officers"].first.dig("user", "name")
    assert_equal president.id, json["officers"].first["membership_id"]
    assert_no_match(/000-0000/, response.body)
  end

  test "役員をまとめて入れ替えられる。並びは部長・副部長・会計の順" do
    newcomer = Membership.create!(circle: alpha, user: users(:unaffiliated), joined_at: Time.current)
    sign_in_as users(:president)
    replace [ member, "treasurer" ], [ newcomer, "vice_president" ], [ vice, "vice_president" ], [ president, "president" ]
    assert_response :ok
    assert_equal [ [ "president", 2 ], [ "vice_president", 3 ], [ "vice_president", 4 ], [ "treasurer", 5 ] ],
                 json["officers"].map { |officer| [ officer["kind"], officer["position"] ] }
    assert_equal 4, alpha.officers.count
  end

  test "入れ替えた直後に、古い副部長は管理者の操作ができなくなり、新しい副部長はできるようになる" do
    sign_in_as users(:president)
    replace [ president, "president" ], [ member, "vice_president" ]
    assert_response :ok

    sign_in_as users(:vice_president)
    get "/api/v1/circles/#{alpha.id}/members"
    assert_response :forbidden, "古い副部長は一般の部員になった"
    get "/api/v1/me"
    assert_equal false, json["circles"].first["admin"]

    sign_in_as users(:member)
    get "/api/v1/circles/#{alpha.id}/members"
    assert_response :ok, "新しい副部長は管理者になった"
  end

  test "部長と副部長を同時に替えられる（自分が外れてもよい）" do
    sign_in_as users(:president)
    replace [ member, "president" ]
    assert_response :ok
    get path
    assert_response :forbidden, "部長を降りた人は、次の操作から管理者ではない"
  end

  test "部長・副部長が0人になる入れ替えは 422。何も変わらない" do
    sign_in_as users(:president)
    before = alpha.officers.pluck(:id)

    replace
    assert_response :unprocessable_entity
    assert_equal "validation_failed", error_code
    assert_equal [ "no_admin" ], error_detail_codes

    replace [ member, "treasurer" ]
    assert_response :unprocessable_entity
    assert_equal [ "no_admin" ], error_detail_codes
    assert_equal before, alpha.officers.reload.pluck(:id)
  end

  test "役は部長・副部長・会計だけ。顧問やその他は役員にできない（422）" do
    sign_in_as users(:president)
    %w[other advisor king].each do |kind|
      replace [ president, "president" ], [ member, kind ]
      assert_response :unprocessable_entity, kind
      assert_includes error_detail_codes, "invalid_kind"
    end
    assert_equal 3, alpha.officers.count
  end

  test "副部長は2人まで、部長と会計は1人まで（422）" do
    third = Membership.create!(circle: alpha, user: users(:unaffiliated), joined_at: Time.current)
    sign_in_as users(:president)

    replace [ president, "vice_president" ], [ vice, "vice_president" ], [ member, "vice_president" ]
    assert_response :unprocessable_entity
    assert_equal [ "too_many_vice_presidents" ], error_detail_codes

    replace [ president, "president" ], [ vice, "president" ]
    assert_response :unprocessable_entity
    assert_equal [ "too_many_presidents" ], error_detail_codes

    replace [ president, "president" ], [ member, "treasurer" ], [ third, "treasurer" ]
    assert_response :unprocessable_entity
    assert_equal [ "too_many_treasurers" ], error_detail_codes
  end

  test "1人に2つの役は付けられない（422）" do
    sign_in_as users(:president)
    replace [ president, "president" ], [ president, "treasurer" ]
    assert_response :unprocessable_entity
    assert_equal [ "duplicate_member" ], error_detail_codes
  end

  test "役員にできるのは在籍中の部員だけ。退部した人、ほかのサークルの人は 422" do
    sign_in_as users(:president)
    [ memberships(:member_alpha_withdrawn), memberships(:other_circle_member_beta) ].each do |membership|
      replace [ president, "president" ], [ membership, "treasurer" ]
      assert_response :unprocessable_entity
      assert_equal [ "not_a_member" ], error_detail_codes
    end
  end

  test "officers を送らないと 422" do
    sign_in_as users(:president)
    api :put, path
    assert_response :unprocessable_entity
    api :put, path, officers: "president"
    assert_response :unprocessable_entity
    assert_equal 3, alpha.officers.count
  end

  test "全体の管理者は、どのサークルの役員も入れ替えられる" do
    sign_in_as users(:super_admin)
    replace [ member, "president" ]
    assert_response :ok
    assert_equal [ member.id ], alpha.officers.reload.map(&:membership_id)
  end
end
