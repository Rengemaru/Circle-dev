require "test_helper"
require_relative "../../support/method_swap"

# 保存期限を過ぎたものを消す処理（Cleanup::Retention）。起点は最後の版ができた日（版がなければ作った日）。
class Cleanup::RetentionTest < ActiveSupport::TestCase
  include MethodSwap
  ZONE = Cleanup::ZONE

  setup do
    @now = ZONE.local(2032, 6, 1, 4)
    @cutoff = @now - 5.years
  end

  def run_retention(now: @now, dry_run: false)
    Cleanup::Retention.new(dry_run: dry_run, now: now).call
  end

  # 版の時刻をずらす（版は書き換えない決まりなので update_all で）
  def age_document!(document, at:)
    document.update_columns(created_at: at)
    DocumentVersion.where(document_id: document.id).update_all(created_at: at)
  end

  def age_everything!(at:)
    Document.update_all(created_at: at)
    DocumentVersion.update_all(created_at: at)
    Event.update_all(created_at: at)
    AuditLog.update_all(created_at: at)
  end

  test "最後の版から年数がたった書類は、確定ずみも下書きも消える。版と版の中の人も一緒に消える" do
    age_everything!(at: @cutoff - 1.day)
    version_ids = DocumentVersion.pluck(:id)

    result = run_retention

    assert_equal 0, Document.count
    assert_not DocumentVersion.exists?(id: version_ids)
    assert_equal 0, VersionPerson.count
    assert_equal result.documents.size, result.deleted[:documents]
    assert result.documents.any?(&:confirmed)
    assert result.documents.any? { |target| !target.confirmed }
  end

  test "期限の境目：最後の版がちょうど年数前より後なら残し、前なら消す" do
    old = documents(:alpha_draft_application)
    fresh = documents(:alpha_officer_report)
    age_document!(old, at: @cutoff - 1.second)
    age_document!(fresh, at: @cutoff + 1.second)

    run_retention

    assert_not Document.exists?(old.id)
    assert Document.exists?(fresh.id)
  end

  test "起点は最後の版。最初の版が古くても、新しい版があれば残す" do
    document = documents(:alpha_camp_application)
    age_document!(document, at: @cutoff - 1.year)
    document.versions.create!(number: 99, kind: :save, content: {}, template_set: "v1", author_name: "架空 一郎", created_at: @cutoff + 1.day)

    run_retention

    assert Document.exists?(document.id)
  end

  test "版が1つもない書類は、作った日から数える" do
    document = Document.create!(circle: circles(:alpha), kind: "event_application", created_at: @cutoff - 1.day)

    run_retention

    assert_not Document.exists?(document.id)
  end

  test "年数は設定（settings の retention_years）に従う" do
    settings(:retention_years).update!(value: "7")
    document = documents(:alpha_draft_application)
    age_document!(document, at: @now - 6.years)

    result = run_retention

    assert_equal 7, result.retention_years
    assert Document.exists?(document.id)
  end

  test "行事は、書類が1つも残らず、作った日から年数がたったものだけ消える" do
    age_everything!(at: @cutoff - 1.day)
    camp_id = events(:alpha_camp).id
    autumn_id = events(:alpha_autumn).id
    report = Document.create!(circle: circles(:alpha), kind: "event_report", event_id: autumn_id, created_at: @now)
    lonely = Event.create!(circle: circles(:alpha), created_at: @cutoff + 1.day)

    run_retention

    assert_not Event.exists?(camp_id)
    assert Event.exists?(autumn_id), "新しい報告書が残っている行事は消さない"
    assert Document.exists?(report.id)
    assert Event.exists?(lonely.id), "まだ年数がたっていない行事は消さない"
  end

  test "操作の記録は、書いた日から年数がたったものが消える" do
    old = audit_logs(:alpha_accept)
    old.class.where(id: old.id).update_all(created_at: @cutoff - 1.day)
    fresh = AuditLog.create!(actor_name: "架空", action: "update_circle", created_at: @cutoff + 1.day)

    result = run_retention

    assert_not AuditLog.exists?(old.id)
    assert AuditLog.exists?(fresh.id)
    assert_equal 1, result.deleted[:audit_logs]
  end

  test "消す前に件数を、消した後に結果を操作の記録に書く。その記録は同じ回では消えない" do
    age_everything!(at: @cutoff - 1.day)
    documents_count = Document.count
    events_count = Event.count

    run_retention

    start = AuditLog.find_by!(action: "purge_expired_start")
    finish = AuditLog.find_by!(action: "purge_expired_finish")
    assert_equal [ nil, "定期の処理" ], [ start.actor_id, start.actor_name ]
    assert_equal({ "retention_years" => 5, "documents" => documents_count, "events" => events_count, "audit_logs" => 1 },
                 start.detail.slice("retention_years", "documents", "events", "audit_logs"))
    assert_equal({ "documents" => documents_count, "events" => events_count, "audit_logs" => 1, "failed" => 0 },
                 finish.detail.slice("documents", "events", "audit_logs", "failed"))
    assert_equal 2, AuditLog.count
  end

  test "一覧だけのときは何も消さず、操作の記録も書かない" do
    age_everything!(at: @cutoff - 1.day)

    assert_no_difference [ -> { Document.count }, -> { Event.count }, -> { AuditLog.count }, -> { DocumentVersion.count } ] do
      result = run_retention(dry_run: true)
      assert result.dry_run
      assert_equal Document.count, result.documents.size
      assert_equal Event.count, result.events
      assert_equal 1, result.audit_logs
      assert_equal circles(:alpha).name, result.documents.first.circle_name
    end
  end

  test "テストの初期データ（今の日付）は、今日動いても何も消えない" do
    assert_no_difference [ -> { Document.count }, -> { Event.count }, -> { AuditLog.count } ] do
      result = run_retention(now: Time.current)
      assert_empty result.documents
    end
  end

  test "書類1つで失敗しても、ほかの書類は消える" do
    age_everything!(at: @cutoff - 1.day)
    broken = documents(:alpha_draft_application)
    retention = Cleanup::Retention.new(dry_run: false, now: @now)
    real_delete = retention.method(:delete_document)
    failing = lambda do |id|
      raise ActiveRecord::StatementInvalid, "架空の失敗" if id == broken.id

      real_delete.call(id)
    end

    result = swap_method(retention, :delete_document, failing) { retention.call }

    assert_equal [ broken.id ], result.failures.map(&:id)
    assert Document.exists?(broken.id)
    assert_equal 1, Document.count
    assert_equal 1, AuditLog.find_by!(action: "purge_expired_finish").detail["failed"]
  end
end
