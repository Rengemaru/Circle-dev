require "test_helper"
require_relative "../../support/method_swap"

# 卒業した人を消す処理（Cleanup::Graduation）。場合ごと：期限の前後、残す／残さない、全体の管理者、学生番号のない人など。
class Cleanup::GraduationTest < ActiveSupport::TestCase
  include MethodSwap
  ZONE = Cleanup::ZONE
  # 卒業予定の年度 2025 の人を消してよくなる時刻（2026-03-31 に年度が終わり、1か月後）
  DEADLINE_2025 = ZONE.local(2026, 5, 1)

  def graduate!(user, year: 2025, keep: user.keep_after_graduation)
    user.update_columns(graduation_year: year, keep_after_graduation: keep)
    user
  end

  def run_graduation(now: DEADLINE_2025, dry_run: false)
    Cleanup::Graduation.new(dry_run: dry_run, now: now).call
  end

  test "卒業予定の年度が終わって1か月後（翌年の5月1日 0:00 日本時間）から消せる" do
    assert_equal ZONE.local(2027, 5, 1), Cleanup::Graduation.deadline(2026)
    assert_equal ZONE.local(2026, 5, 1), Cleanup::Graduation.deadline(2025)
  end

  test "期限の直前は消さず、期限になったら消す" do
    graduate!(users(:president))

    before = run_graduation(now: DEADLINE_2025 - 1.second)
    assert_empty before.targets
    assert User.exists?(users(:president).id)

    after = run_graduation(now: DEADLINE_2025)
    assert_equal [ users(:president).id ], after.deleted.map(&:id)
    assert_not User.exists?(users(:president).id)
  end

  test "卒業予定の年度がまだ先の人と、空の人は消さない" do
    graduate!(users(:president), year: 2026)
    graduate!(users(:member), year: nil)

    result = run_graduation(now: ZONE.local(2027, 4, 30, 23, 59))

    assert_empty result.targets
    assert User.exists?(users(:president).id)
    assert User.exists?(users(:member).id)
  end

  test "学生番号のない人は、卒業予定の年度が書いてあっても消さない" do
    users(:staff).update_columns(graduation_year: 2020)
    users(:super_admin).update_columns(graduation_year: 2020)

    result = run_graduation(now: ZONE.local(2030, 1, 1))

    assert_not_includes result.targets.map(&:id), users(:staff).id
    assert User.exists?(users(:staff).id)
    assert User.exists?(users(:super_admin).id)
  end

  test "全体の管理者のアドレスの人は、学生番号があって期限を過ぎていても消さない" do
    graduate!(users(:president))

    with_auth_config(super_admin_emails: [ users(:president).email ]) do
      result = run_graduation
      assert_empty result.targets
    end
    assert User.exists?(users(:president).id)
  end

  test "停止中の人も、期限を過ぎていれば消す" do
    graduate!(users(:suspended))

    run_graduation

    assert_not User.exists?(users(:suspended).id)
  end

  test "所属・役員・入部申請・ブロックは一緒に消え、作成者や受理した人などの列はひもだけ空になる" do
    president = graduate!(users(:president))
    membership_ids = president.memberships.pluck(:id)
    officer_ids = Officer.joins(:membership).where(memberships: { user_id: president.id }).pluck(:id)
    created_document_ids = Document.where(created_by: president).pluck(:id)
    assert officer_ids.any? && created_document_ids.any?

    run_graduation

    assert_not Membership.exists?(id: membership_ids)
    assert_not Officer.exists?(id: officer_ids)
    assert_not JoinRequest.exists?(user_id: president.id)
    assert_not CircleBlock.exists?(user_id: president.id)
    # 書類は消えない。作成者のひもだけ空になる（開発者の決定・TASK_24）
    assert_equal created_document_ids.sort, Document.where(id: created_document_ids).pluck(:id).sort
    assert Document.where(id: created_document_ids).all? { |document| document.created_by_id.nil? }
    assert_nil circle_blocks(:staff_blocked_by_alpha).reload.blocked_by_id
  end

  test "「残す」人：過去の名簿・版の作成者・操作の記録に氏名と学生番号が残り、ひもだけ外れる" do
    president = graduate!(users(:president), keep: true)
    row = version_people(:camp_responsible)
    log = audit_logs(:alpha_accept)
    people_before = VersionPerson.count

    run_graduation

    row.reload
    assert_nil row.user_id
    assert_equal [ "9900001", "架空 一郎", false ], [ row.student_id, row.name, row.anonymized ]
    assert_equal "000-0000-0001", row.extra["phone"]
    assert_equal people_before, VersionPerson.count
    assert_equal "架空 一郎", document_versions(:alpha_camp_application_v1).reload.author_name
    log.reload
    assert_nil log.actor_id
    assert_equal "架空 一郎", log.actor_name
    assert_not User.exists?(president.id)
  end

  test "「残さない」人：名簿の行は残して氏名・学生番号・電話を消し、版の作成者と操作の記録の「誰が」を匿名にする" do
    president = graduate!(users(:president), keep: false)
    row = version_people(:camp_responsible)
    people_before = VersionPerson.count

    run_graduation

    row.reload
    assert_equal [ nil, nil, nil, {}, true ], [ row.user_id, row.student_id, row.name, row.extra, row.anonymized ]
    assert_equal people_before, VersionPerson.count, "行は消さない（人数が変わらない）"
    assert_equal "匿名", document_versions(:alpha_camp_application_v1).reload.author_name
    assert_equal "匿名", audit_logs(:alpha_accept).reload.actor_name
    assert_not User.exists?(president.id)

    # 記入内容として読み直すと、責任者の氏名は「匿名」と出る
    version = document_versions(:alpha_camp_application_v1)
    data = Documents::Snapshot.read(DocumentKind.find("event_application"), version)
    assert_equal "匿名", data["responsible_name"]
    assert_nil data["responsible_student_id"]
  end

  test "「残すか」が空の人は「残さない」として扱う" do
    graduate!(users(:president), keep: nil)

    result = run_graduation

    assert_not result.targets.first.keep
    assert version_people(:camp_responsible).reload.anonymized
  end

  test "「残さない」人：操作の記録の「対象」に入った氏名と学生番号も匿名にする。ほかの人の分は変えない" do
    member = graduate!(users(:member), keep: false)
    president = users(:president)
    logs = {
      block: AuditLog.create!(actor: president, actor_name: president.name, circle: circles(:alpha), action: "block_user",
                              detail: { user_id: member.id, user_name: member.name }),
      officers: AuditLog.create!(actor: president, actor_name: president.name, circle: circles(:alpha), action: "change_officers",
                                 detail: { before: [ { kind: "president", user_id: president.id, user_name: president.name },
                                                     { kind: "other", user_id: member.id, user_name: member.name } ], after: [] }),
      phone: AuditLog.create!(actor: users(:super_admin), actor_name: "架空 執行部", action: "view_phone", target_type: "User", target_id: member.id,
                              detail: { user_name: member.name, student_id: member.student_id, reason: "架空の理由" }, operator_name: "架空 担当")
    }

    run_graduation

    assert_equal({ "user_id" => member.id, "user_name" => "匿名" }, logs[:block].reload.detail)
    before = logs[:officers].reload.detail["before"]
    assert_equal president.name, before[0]["user_name"]
    assert_equal "匿名", before[1]["user_name"]
    phone = logs[:phone].reload.detail
    assert_equal [ "匿名", "匿名", "架空の理由" ], phone.values_at("user_name", "student_id", "reason")
    assert_equal "架空 執行部", logs[:phone].actor_name
  end

  test "「残さない」人：ほかの人の書きかけ（自動保存の控え）は残し、その人の所だけ匿名にする" do
    member = graduate!(users(:member), keep: false)
    president = users(:president)
    document = documents(:alpha_draft_application)
    document.update_columns(autosave: {
      "event_name" => "架空の行事",
      "responsible_student_id" => member.student_id, "responsible_name" => member.name, "responsible_phone" => member.phone,
      "participants" => [ { "user_id" => member.id, "student_id" => member.student_id, "name" => member.name },
                          { "user_id" => president.id, "student_id" => president.student_id, "name" => president.name } ]
    }, autosave_author_id: president.id)

    run_graduation

    autosave = document.reload.autosave
    assert_equal "架空の行事", autosave["event_name"]
    assert_equal [ nil, "匿名", nil ], autosave.values_at("responsible_student_id", "responsible_name", "responsible_phone")
    assert_equal({ "user_id" => nil, "student_id" => nil, "name" => "匿名" }, autosave["participants"][0])
    assert_equal president.name, autosave["participants"][1]["name"]
    assert_equal president.id, document.autosave_author_id
  end

  test "一覧だけのときは何も変えず、操作の記録も書かない" do
    graduate!(users(:president))
    graduate!(users(:member), keep: false)

    assert_no_difference -> { User.count } do
      assert_no_difference -> { AuditLog.count } do
        result = run_graduation(dry_run: true)
        assert result.dry_run
        assert_equal %w[9900001 9900003], result.targets.map(&:student_id)
        assert_equal [ true, false ], result.targets.map(&:keep)
        assert_includes result.targets.first.circles, circles(:alpha).name
      end
    end
    assert_not version_people(:camp_participant_1).reload.anonymized
  end

  test "消す前に件数を、消した後に結果を、操作の記録に書く（氏名と学生番号は書かない）" do
    graduate!(users(:president), keep: true)
    graduate!(users(:member), keep: false)

    run_graduation

    start = AuditLog.find_by!(action: "purge_graduates_start")
    finish = AuditLog.find_by!(action: "purge_graduates_finish")
    assert start.created_at <= finish.created_at
    assert_equal [ nil, "定期の処理", nil ], [ start.actor_id, start.actor_name, start.circle_id ]
    assert_equal({ "users" => 2, "keep" => 1, "anonymize" => 1 }, start.detail.slice("users", "keep", "anonymize"))
    assert_equal({ "planned" => 2, "deleted" => 2, "anonymized" => 1, "failed" => 0 }, finish.detail.slice("planned", "deleted", "anonymized", "failed"))
    text = [ start.detail, finish.detail ].to_json
    [ "9900001", "9900003", "架空 一郎", "架空 三子" ].each { |word| assert_not_includes text, word }
  end

  test "消す人がいなければ、操作の記録は書かない" do
    assert_no_difference -> { AuditLog.count } do
      run_graduation
    end
  end

  test "部長・副部長が1人もいなくなったサークルを、結果の記録に書く" do
    graduate!(users(:president))
    graduate!(users(:vice_president))

    result = run_graduation

    assert_equal [ circles(:alpha).id ], result.circles_without_admin
    assert_equal [ circles(:alpha).id ], AuditLog.find_by!(action: "purge_graduates_finish").detail["circles_without_admin"]
  end

  test "1人の途中で失敗しても、その人は元のまま残り、ほかの人は消える" do
    graduate!(users(:president), keep: false)
    graduate!(users(:member), keep: false)
    president_id = users(:president).id
    real_new = Cleanup::Anonymizer.method(:new)
    failing = lambda do |user|
      anonymizer = real_new.call(user)
      next anonymizer unless user.id == president_id

      # 名簿を匿名にした後で失敗する（途中まで書き換えた状態）
      def anonymizer.call
        super_rows = VersionPerson.where(user_id: @user_id)
        super_rows.update_all(name: nil, anonymized: true)
        raise ActiveRecord::StatementInvalid, "架空の失敗"
      end
      anonymizer
    end

    result = swap_method(Cleanup::Anonymizer, :new, failing) { run_graduation }

    assert_equal [ president_id ], result.failures.map(&:id)
    assert User.exists?(president_id), "失敗した人は消えない"
    row = version_people(:camp_responsible).reload
    assert_equal [ "架空 一郎", false, president_id ], [ row.name, row.anonymized, row.user_id ], "途中の書き換えも元に戻る"
    assert_not User.exists?(users(:member).id), "ほかの人は消える"
    assert_equal 1, AuditLog.find_by!(action: "purge_graduates_finish").detail["failed"]
  end
end
