require "test_helper"

# 権限の表（Notion「テスト設計」3-1）。
#
# API の経路ごとに、7種類の人で呼んで、返事が決まりどおりかを確かめる。
# 経路を足したら ROUTES に1行足す。
#
#   誰で呼ぶか             期待
#   ログインしていない     全部 401
#   停止中の人             /me とログアウト以外 403
#   無所属の人             サークルの中のものは 404
#   ほかのサークルの部員   サークルの中のものは 404
#   一般の部員             管理者の操作は 403
#   部長・副部長           できる（全体の管理の口は 403）
#   全体の管理者           できる
#
# 1行の形：[ 方法, 住所, 送る中身, 要る役割, できたときの状態, 例外 ]
#   要る役割 … :anyone（誰でも）、:member（部員）、:admin（管理者）、:super_admin（全体の管理者だけ）
#   例外     … 表の決まりと違う人だけ { 人: 状態 } で書く
class PermissionsTest < ActionDispatch::IntegrationTest
  PEOPLE = %i[anonymous suspended unaffiliated other_circle_member member president vice_president super_admin].freeze

  ROUTES = [
    # 自分と入口
    [ :get, "/api/v1/me", nil, :anyone, 200, { suspended: 200 } ], # 停止中の人も自分の情報は見られる
    [ :delete, "/api/v1/session", nil, :anyone, 204, { suspended: 204 } ], # 停止中の人もログアウトできる
    [ :patch, "/api/v1/me", { name: "架空 直した" }, :anyone, 200, {} ],
    [ :get, "/api/v1/departments/00", nil, :anyone, 200, {} ],
    [ :get, "/api/v1/circles", nil, :anyone, 200, {} ],
    [ :get, "/api/v1/settings", nil, :anyone, 200, {} ],
    # 入部申請は誰でもできるが、学生番号のない人（全体の管理者の共用アドレスも）は 403
    [ :post, "/api/v1/circles/:gamma/join_requests", nil, :anyone, 201, { super_admin: 403 } ],

    # ホーム
    [ :get, "/api/v1/circles/:alpha/home", nil, :member, 200, {} ],

    # サークルの管理
    [ :get, "/api/v1/circles/:alpha", nil, :member, 200, {} ],
    [ :patch, "/api/v1/circles/:alpha", { room_number: "A-202" }, :admin, 200, {} ],
    [ :get, "/api/v1/circles/:alpha/members", nil, :admin, 200, {} ],
    [ :get, "/api/v1/circles/:alpha/members?withdrawn=true", nil, :admin, 200, {} ],
    [ :get, "/api/v1/circles/:alpha/join_requests", nil, :admin, 200, {} ],
    [ :post, "/api/v1/join_requests/:pending_request/accept", nil, :admin, 200, {} ],
    [ :post, "/api/v1/join_requests/:pending_request/reject", nil, :admin, 200, {} ],
    [ :delete, "/api/v1/join_requests/:decided_request", nil, :admin, 204, {} ],
    [ :get, "/api/v1/circles/:alpha/blocks", nil, :admin, 200, {} ],
    [ :post, "/api/v1/circles/:alpha/blocks", { user_id: :unaffiliated_user }, :admin, 201, {} ],
    [ :delete, "/api/v1/blocks/:block", nil, :admin, 204, {} ],
    [ :post, "/api/v1/memberships/:member_membership/withdraw", nil, :admin, 200, {} ],
    [ :post, "/api/v1/circles/:alpha/memberships/mark_submitted", { form: "entry", membership_ids: [ :member_membership ] }, :admin, 200, {} ],
    [ :get, "/api/v1/circles/:alpha/officers", nil, :admin, 200, {} ],
    [ :put, "/api/v1/circles/:alpha/officers", { officers: [ { membership_id: :president_membership, kind: "president" } ] }, :admin, 200, {} ],
    [ :get, "/api/v1/circles/:alpha/advisors", nil, :member, 200, {} ],
    [ :post, "/api/v1/circles/:alpha/advisors", { name: "架空 新顧問" }, :admin, 201, {} ],
    [ :patch, "/api/v1/advisors/:advisor", { title: "准教授" }, :admin, 200, {} ],
    [ :delete, "/api/v1/advisors/:advisor", nil, :admin, 204, {} ],
    [ :get, "/api/v1/circles/:alpha/audit_logs", nil, :admin, 200, {} ],

    # 書類
    [ :get, "/api/v1/circles/:alpha/document_kinds", nil, :member, 200, {} ],
    [ :get, "/api/v1/circles/:alpha/document_kinds/:event_application_kind", nil, :member, 200, {} ],
    [ :get, "/api/v1/circles/:alpha/members/selectable", nil, :member, 200, {} ],
    [ :get, "/api/v1/circles/:alpha/documents", nil, :member, 200, {} ],
    [ :post, "/api/v1/circles/:alpha/documents", { kind: "event_application" }, :member, 201, {} ],
    [ :get, "/api/v1/documents/:draft", nil, :member, 200, {} ],
    [ :put, "/api/v1/documents/:draft/autosave", { base_version: 1, content: { event_name: "架空の行事（控え）" } }, :member, 200, {} ],
    [ :delete, "/api/v1/documents/:draft/autosave", nil, :member, 200, {} ],
    [ :get, "/api/v1/documents/:draft/versions", nil, :member, 200, {} ],
    [ :get, "/api/v1/documents/:draft/versions/1", nil, :member, 200, {} ],
    [ :post, "/api/v1/documents/:draft/versions", { kind: "save", base_version: 1, content: { event_name: "架空の行事" } }, :member, 201, {} ],
    [ :post, "/api/v1/documents/:confirmed/unconfirm", nil, :admin, 200, {} ],
    [ :delete, "/api/v1/documents/:draft", nil, :admin, 204, {} ],
    [ :get, "/api/v1/documents/:confirmed/pdf", nil, :member, 200, {} ],
    [ :get, "/api/v1/documents/:draft/versions/1/diff", nil, :member, 200, {} ],
    [ :post, "/api/v1/documents/:draft/versions/1/revert", nil, :admin, 200, {} ],
    [ :post, "/api/v1/documents/:draft/duplicate", nil, :member, 201, {} ],
    [ :get, "/api/v1/circles/:alpha/events?reportable=true", nil, :member, 200, {} ],

    # 全体の管理（強い操作は operator_name つき）
    [ :get, "/api/v1/admin/circles", nil, :super_admin, 200, {} ],
    [ :post, "/api/v1/admin/circles", { name: "架空サークルE" }, :super_admin, 201, {} ],
    [ :patch, "/api/v1/admin/circles/:beta", { status: "inactive", operator_name: "架空 操作者" }, :super_admin, 200, {} ],
    [ :put, "/api/v1/admin/circles/:gamma/officers", { officers: [ { user_id: :unaffiliated_user, kind: "president" } ], operator_name: "架空 操作者" },
      :super_admin, 200, {} ],
    [ :get, "/api/v1/admin/users", nil, :super_admin, 200, {} ],
    [ :get, "/api/v1/admin/users?assignable=true", nil, :super_admin, 200, {} ],
    [ :post, "/api/v1/admin/users/:unaffiliated_user/suspend", { reason: "架空の理由", operator_name: "架空 操作者" }, :super_admin, 200, {} ],
    [ :post, "/api/v1/admin/users/:suspended_user/resume", { operator_name: "架空 操作者" }, :super_admin, 200, {} ],
    [ :post, "/api/v1/admin/users/:member_user/phone_views", { reason: "架空の理由", operator_name: "架空 操作者" }, :super_admin, 200, {} ],
    [ :get, "/api/v1/admin/audit_logs", nil, :super_admin, 200, {} ],
    [ :get, "/api/v1/admin/audit_logs/actors", nil, :super_admin, 200, {} ],
    [ :get, "/api/v1/admin/settings", nil, :super_admin, 200, {} ],
    [ :patch, "/api/v1/admin/settings", { retention_years: 6 }, :super_admin, 200, {} ],
    [ :get, "/api/v1/admin/home", nil, :super_admin, 200, {} ]
  ].freeze

  # 表の決まり。role は経路に要る役割、person は呼ぶ人。
  def self.expected_status(person, role, success, exceptions)
    return exceptions[person] if exceptions.key?(person)

    case person
    when :anonymous then 401
    when :suspended then 403
    when :super_admin then success
    else
      return 403 if role == :super_admin # 全体の管理の口は、全体の管理者のほかは誰でも 403

      expected_for_circle_people(person, role, success)
    end
  end

  def self.expected_for_circle_people(person, role, success)
    case person
    when :unaffiliated, :other_circle_member then role == :anyone ? success : 404
    when :member then role == :admin ? 403 : success
    else success
    end
  end

  setup { Department.table = { "00" => { "faculty" => "架空学部", "department" => "架空学科", "faculty_short" => "架空", "department_short" => "架空" } } }
  teardown { Department.table = nil }

  ROUTES.each do |method, path, params, role, success, exceptions|
    PEOPLE.each do |person|
      expected = expected_status(person, role, success, exceptions)

      test "#{method.upcase} #{path} を #{person} で呼ぶと #{expected}" do
        sign_in_as users(person) unless person == :anonymous
        api method, fill(path), fill(params)
        body = response.media_type == "application/pdf" ? "(PDF)" : response.body
        assert_response expected, "#{method.upcase} #{path}（#{person}）: #{body}"
        assert error_code.present?, "エラーは決まった形で返す" if expected >= 400
      end
    end
  end

  test "表には、この API の経路が全部入っている（足し忘れを見つける）" do
    listed = ROUTES.map { |method, path, *| [ method.to_s.upcase, path.sub(/\?.*/, "").gsub(%r{/:[a-z_]+|/00\b|/1\b}, "/:x").sub("/api/v1", "") ] }.uniq
    actual = Rails.application.routes.routes.filter_map do |route|
      path = route.path.spec.to_s.sub("(.:format)", "")
      next unless path.start_with?("/api/v1/")
      next if path.start_with?("/api/v1/auth/") # ログインの口は、ログインの前に使う（表の例外）
      next if route.verb == "POST" && path == "/api/v1/me" # 初回登録は me_test.rb で確かめている

      [ route.verb, path.gsub(%r{/:[a-z_]+}, "/:x").sub("/api/v1", "") ]
    end.uniq
    assert_equal [], actual - listed, "権限の表にない経路がある"
  end

  private

  # 住所や中身の :名前 を、架空のデータの ID に置き換える。
  def fill(value)
    case value
    when String then value.gsub(/:([a-z_]+)/) { ids.fetch(Regexp.last_match(1).to_sym) }
    when Symbol then ids.fetch(value)
    when Array then value.map { |item| fill(item) }
    when Hash then value.transform_values { |item| fill(item) }
    else value
    end
  end

  def ids
    @ids ||= {
      alpha: circles(:alpha).id,
      beta: circles(:beta).id,
      gamma: circles(:gamma).id,
      member_user: users(:member).id,
      suspended_user: users(:suspended).id,
      pending_request: join_requests(:other_to_alpha).id,
      decided_request: join_requests(:member_to_alpha).id,
      block: circle_blocks(:staff_blocked_by_alpha).id,
      member_membership: memberships(:member_alpha).id,
      president_membership: memberships(:president_alpha).id,
      advisor: advisors(:alpha_advisor).id,
      unaffiliated_user: users(:unaffiliated).id,
      event_application_kind: "event_application",
      draft: documents(:alpha_draft_application).id,
      confirmed: documents(:alpha_confirmed_application).id
    }
  end
end
