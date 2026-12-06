require "test_helper"

# 止まっているサークルは読むだけ（開発者の決定・2026-12-05）。
#   読む口と PDF は通す。サークルの中の書き込みは全部 403（code は circle_suspended）。全体の管理者も同じ。
#   権限の確かめが先：部員でない人には 404、一般の部員が管理者の操作をしたら 403（forbidden）。
class SuspendedCircleTest < ActionDispatch::IntegrationTest
  setup do
    @alpha = circles(:alpha)
    @alpha.update!(status: :inactive)
    @draft = documents(:alpha_draft_application)
    @confirmed = documents(:alpha_confirmed_application)
  end

  def reads
    [
      "/api/v1/circles/#{@alpha.id}", "/api/v1/circles/#{@alpha.id}/members", "/api/v1/circles/#{@alpha.id}/join_requests",
      "/api/v1/circles/#{@alpha.id}/blocks", "/api/v1/circles/#{@alpha.id}/officers", "/api/v1/circles/#{@alpha.id}/advisors",
      "/api/v1/circles/#{@alpha.id}/audit_logs", "/api/v1/circles/#{@alpha.id}/document_kinds",
      "/api/v1/circles/#{@alpha.id}/document_kinds/event_application", "/api/v1/circles/#{@alpha.id}/members/selectable",
      "/api/v1/circles/#{@alpha.id}/documents", "/api/v1/documents/#{@draft.id}", "/api/v1/documents/#{@draft.id}/versions",
      "/api/v1/documents/#{@draft.id}/versions/1", "/api/v1/documents/#{@confirmed.id}/pdf",
      "/api/v1/documents/#{@draft.id}/versions/1/diff", "/api/v1/circles/#{@alpha.id}/events?reportable=true",
      "/api/v1/circles/#{@alpha.id}/home"
    ]
  end

  def writes
    [
      [ :post, "/api/v1/circles/#{@alpha.id}/documents", { kind: "event_application" } ],
      [ :put, "/api/v1/documents/#{@draft.id}/autosave", { base_version: 1, content: { event_name: "控え" } } ],
      [ :delete, "/api/v1/documents/#{@draft.id}/autosave", nil ],
      [ :post, "/api/v1/documents/#{@draft.id}/versions", { kind: "save", base_version: 1, content: { event_name: "保存" } } ],
      [ :post, "/api/v1/documents/#{@draft.id}/versions", { kind: "confirm", base_version: 1 } ],
      [ :post, "/api/v1/documents/#{@confirmed.id}/unconfirm", nil ],
      [ :delete, "/api/v1/documents/#{@draft.id}", nil ],
      [ :post, "/api/v1/documents/#{@draft.id}/versions/1/revert", nil ],
      [ :post, "/api/v1/documents/#{@draft.id}/duplicate", nil ],
      [ :post, "/api/v1/circles/#{@alpha.id}/documents", { kind: "event_report", event_id: events(:alpha_autumn).id } ],
      [ :post, "/api/v1/join_requests/#{join_requests(:other_to_alpha).id}/accept", nil ],
      [ :post, "/api/v1/join_requests/#{join_requests(:other_to_alpha).id}/reject", nil ],
      [ :delete, "/api/v1/join_requests/#{join_requests(:member_to_alpha).id}", nil ],
      [ :post, "/api/v1/circles/#{@alpha.id}/blocks", { user_id: users(:unaffiliated).id } ],
      [ :delete, "/api/v1/blocks/#{circle_blocks(:staff_blocked_by_alpha).id}", nil ],
      [ :post, "/api/v1/memberships/#{memberships(:member_alpha).id}/withdraw", nil ],
      [ :post, "/api/v1/circles/#{@alpha.id}/memberships/mark_submitted", { form: "entry", membership_ids: [ memberships(:member_alpha).id ] } ],
      [ :put, "/api/v1/circles/#{@alpha.id}/officers", { officers: [ { membership_id: memberships(:president_alpha).id, kind: "president" } ] } ],
      [ :patch, "/api/v1/circles/#{@alpha.id}", { room_number: "A-202" } ],
      [ :post, "/api/v1/circles/#{@alpha.id}/advisors", { name: "架空 新顧問" } ],
      [ :patch, "/api/v1/advisors/#{advisors(:alpha_advisor).id}", { title: "准教授" } ],
      [ :delete, "/api/v1/advisors/#{advisors(:alpha_advisor).id}", nil ]
    ]
  end

  def snapshot
    [ Document.count, DocumentVersion.count, Event.count, Membership.active.count, Officer.count, Advisor.count, CircleBlock.count, AuditLog.count,
      JoinRequest.pending.count, JoinRequest.count, @alpha.reload.room_number, @draft.reload.autosave, @confirmed.reload.confirmed_at ]
  end

  test "止まっているサークルでも、読む口と PDF は通る" do
    sign_in_as users(:president)
    reads.each do |path|
      api :get, path
      assert_response :ok, path
    end
    api :get, "/api/v1/documents/#{@draft.id}"
    assert_equal({ "edit" => false, "confirm" => false, "unconfirm" => false, "delete" => false, "revert" => false, "duplicate" => false,
                   "pdf" => false, "read_only_reason" => "circle_suspended" },
                 json["document"]["permissions"])
  end

  %i[president super_admin].each do |person|
    test "止まっているサークルへの書き込みは、#{person} でも全部 403（circle_suspended）で、何も変わらない" do
      sign_in_as users(person)
      before = snapshot
      writes.each do |method, path, params|
        api method, path, params
        assert_response :forbidden, "#{method} #{path}: #{response.body}"
        assert_equal "circle_suspended", error_code, "#{method} #{path}"
      end
      assert_equal before, snapshot
    end
  end

  test "入部申請も 403（circle_suspended）。サークルの一覧には出ない" do
    sign_in_as users(:unaffiliated)
    api :post, "/api/v1/circles/#{circles(:dormant).id}/join_requests"
    assert_response :forbidden
    assert_equal "circle_suspended", error_code
    api :get, "/api/v1/circles"
    assert_not_includes json["circles"].map { |row| row["id"] }, @alpha.id
  end

  test "権限の確かめが先：部員でない人には 404、一般の部員が管理者の操作をしたら 403（forbidden）" do
    sign_in_as users(:other_circle_member)
    api :put, "/api/v1/documents/#{@draft.id}/autosave", base_version: 1, content: { event_name: "控え" }
    assert_response :not_found
    api :post, "/api/v1/circles/#{@alpha.id}/documents", kind: "event_application"
    assert_response :not_found

    sign_in_as users(:member)
    api :post, "/api/v1/documents/#{@confirmed.id}/unconfirm"
    assert_equal [ 403, "forbidden" ], [ response.status, error_code ]
    api :patch, "/api/v1/circles/#{@alpha.id}", room_number: "A-202"
    assert_equal [ 403, "forbidden" ], [ response.status, error_code ]
    api :put, "/api/v1/documents/#{@draft.id}/autosave", base_version: 1, content: { event_name: "控え" }
    assert_equal [ 403, "circle_suspended" ], [ response.status, error_code ]
  end

  test "再開すると、また書ける" do
    @alpha.update!(status: :active)
    sign_in_as users(:member)
    api :put, "/api/v1/documents/#{@draft.id}/autosave", base_version: 1, content: { event_name: "控え" }
    assert_response :ok
  end

  # 全体の管理の口のうち、止まっているサークルにも効く2つ（例外）。Admin::CirclesController の頭の説明を参照
  test "例外：全体の管理者は、止まっているサークルの管理者を指定できる（再開の前に決めるため）" do
    sign_in_as users(:super_admin)
    api :put, "/api/v1/admin/circles/#{@alpha.id}/officers",
        officers: [ { user_id: users(:member).id, kind: "president" } ], operator_name: "架空 操作者"
    assert_response :ok
    assert_equal [ users(:member).id ], json["officers"].map { |row| row.dig("user", "id") }
    assert @alpha.reload.inactive?, "指定しても、止まったまま"
  end

  test "例外：全体の管理者が再開すると、管理者がまた書ける" do
    sign_in_as users(:super_admin)
    api :patch, "/api/v1/admin/circles/#{@alpha.id}", status: "active", operator_name: "架空 操作者"
    assert_response :ok
    assert_equal "active", json.dig("circle", "status")

    sign_in_as users(:president)
    api :patch, "/api/v1/circles/#{@alpha.id}", room_number: "A-202"
    assert_response :ok
  end

  test "全体の管理者が止めると、そのサークルへの書き込みは次の操作から 403 になる" do
    @alpha.update!(status: :active)
    sign_in_as users(:super_admin)
    api :patch, "/api/v1/admin/circles/#{@alpha.id}", status: "inactive", operator_name: "架空 操作者"
    assert_response :ok

    sign_in_as users(:member)
    api :put, "/api/v1/documents/#{@draft.id}/autosave", base_version: 1, content: { event_name: "控え" }
    assert_equal [ 403, "circle_suspended" ], [ response.status, error_code ]
  end
end
