require "test_helper"

# 電話番号を返す場所（Notion「API 設計」§4、「テスト設計」3-2）。
#
# 利用者の電話番号を返すのは、自分の /me だけ（書類の内容と、全体の管理者の phone_views はまだない）。
# このタスクで作った「読む」経路の返事に、利用者の電話番号が1つも入っていないことを、全部の返事を調べて確かめる。
# 顧問の電話番号（利用者ではない）は、管理者にだけ返す。circle_settings_test.rb で確かめている。
class PhonePrivacyTest < ActionDispatch::IntegrationTest
  def paths
    alpha = circles(:alpha).id
    [
      "/api/v1/circles",
      "/api/v1/circles/#{alpha}",
      "/api/v1/circles/#{alpha}/members",
      "/api/v1/circles/#{alpha}/members?withdrawn=true",
      "/api/v1/circles/#{alpha}/join_requests?status=all",
      "/api/v1/circles/#{alpha}/blocks",
      "/api/v1/circles/#{alpha}/officers",
      "/api/v1/circles/#{alpha}/audit_logs"
    ]
  end

  test "架空の利用者は、みんな電話番号を持っている（このテストが空振りしないように）" do
    assert users(:president).phone.present?
    assert users(:member).phone.present?
    assert users(:other_circle_member).phone.present?
  end

  %i[president super_admin].each do |person|
    test "#{person} が読む一覧に、利用者の電話番号が入っていない" do
      phones = User.where.not(phone: nil).pluck(:phone)
      sign_in_as users(person)
      # 記録にも入らないことを見るため、先にいくつか操作しておく
      api :post, "/api/v1/join_requests/#{join_requests(:other_to_alpha).id}/accept"
      api :post, "/api/v1/memberships/#{memberships(:member_alpha).id}/withdraw"

      paths.each do |path|
        get path
        assert_response :ok, path
        phones.each { |phone| assert_not_includes response.body, phone, "#{path} に電話番号が入っている" }
        assert_no_match(/"phone"/, response.body, "#{path} に phone の項目がある")
      end
    end
  end

  test "書き込みの返事（受理、退部、ブロック、役員の入れ替え）にも、利用者の電話番号が入っていない" do
    alpha = circles(:alpha).id
    sign_in_as users(:president)
    [
      [ :post, "/api/v1/join_requests/#{join_requests(:other_to_alpha).id}/accept", nil ],
      [ :post, "/api/v1/circles/#{alpha}/blocks", { user_id: users(:unaffiliated).id } ],
      [ :post, "/api/v1/memberships/#{memberships(:member_alpha).id}/withdraw", nil ],
      [ :put, "/api/v1/circles/#{alpha}/officers", { officers: [ { membership_id: memberships(:president_alpha).id, kind: "president" } ] } ]
    ].each do |method, path, params|
      api method, path, params
      assert_includes [ 200, 201 ], response.status, path
      assert_no_match(/000-0000/, response.body, path)
    end
  end
end
