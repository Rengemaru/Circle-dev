module Cleanup
  # 保存期限を過ぎたものを消す（DB 設計 §4。年数は settings の retention_years、今は5年）。
  #
  #   書類     … 最後の版ができた日（版が1つもない書類は作った日）から年数がたったもの。確定ずみも下書きも同じ。
  #              版と版の中の人は DB の外部キー（ON DELETE CASCADE）が一緒に消す。1つずつ別のトランザクションで消す
  #   行事     … 書類が1つも残っていない行事のうち、作った日から年数がたったもの
  #   操作の記録 … 書いた日から年数がたったもの
  #
  # 消す順番は 書類 → 行事 → 操作の記録。この処理が書く記録（purge_expired_start）は新しいので、同じ回では消えない。
  class Retention
    DocumentTarget = Data.define(:id, :circle_name, :kind, :last_activity_at, :confirmed)
    Result = Data.define(:dry_run, :as_of, :retention_years, :cutoff, :documents, :events, :audit_logs, :deleted, :failures)

    # 書類の最後の動き（最後の版ができた時刻。版がなければ書類を作った時刻）
    LAST_ACTIVITY_SQL = "COALESCE((SELECT MAX(document_versions.created_at) FROM document_versions " \
                        "WHERE document_versions.document_id = documents.id), documents.created_at)".freeze

    def initialize(dry_run:, now: Time.current)
      @dry_run = dry_run
      @now = now.in_time_zone(ZONE)
      @years = Setting.retention_years
      @cutoff = @now - @years.years
    end

    def call
      documents = expired_documents
      remaining_ids = Document.where.not(id: documents.map(&:id))
      event_count = expired_events(remaining_ids).count
      audit_count = expired_audit_logs.count
      result = { dry_run: @dry_run, as_of: @now, retention_years: @years, cutoff: @cutoff,
                 documents: documents, events: event_count, audit_logs: audit_count }
      return Result.new(**result, deleted: {}, failures: []) if @dry_run || (documents.empty? && event_count.zero? && audit_count.zero?)

      Cleanup.record!("purge_expired_start", base_detail.merge(documents: documents.size, events: event_count, audit_logs: audit_count), at: @now)
      failures = []
      deleted = { documents: purge_documents(documents, failures), events: purge_events(failures), audit_logs: purge_audit_logs }
      Cleanup.record!("purge_expired_finish", base_detail.merge(deleted).merge(failed: failures.size), at: [ Time.current, @now ].max)
      Result.new(**result, deleted: deleted, failures: failures)
    end

    def expired_documents
      expired_documents_scope.includes(:circle).select("documents.*", "#{LAST_ACTIVITY_SQL} AS last_activity_at")
                             .order(Arel.sql("last_activity_at"), :id).map do |document|
        DocumentTarget.new(id: document.id, circle_name: document.circle.name, kind: document.kind,
                           last_activity_at: document.last_activity_at.in_time_zone(ZONE), confirmed: document.confirmed?)
      end
    end

    private

    def base_detail
      { as_of: @now.iso8601, retention_years: @years, cutoff: @cutoff.iso8601 }
    end

    def expired_documents_scope
      Document.where("#{LAST_ACTIVITY_SQL} < ?", @cutoff)
    end

    def expired_events(remaining_documents = Document.all)
      Event.where(created_at: ...@cutoff).where.not(id: remaining_documents.where.not(event_id: nil).select(:event_id))
    end

    def expired_audit_logs
      AuditLog.where(created_at: ...@cutoff)
    end

    def purge_documents(documents, failures)
      documents.count do |target|
        Document.transaction do
          # 数えた後に新しい版ができていたら消さない（同じ条件で読み直す）
          next false unless expired_documents_scope.lock.exists?(id: target.id)

          delete_document(target.id)
        end
      rescue StandardError => e
        failures << Failure.new(id: target.id, error: e.class.name)
        Rails.logger.error("[cleanup] 書類を消せませんでした document_id=#{target.id} #{e.class}: #{e.message}")
        false
      end
    end

    def delete_document(id)
      Document.where(id: id).delete_all.positive?
    end

    def purge_events(failures)
      expired_events.pluck(:id).count do |event_id|
        Event.transaction do
          next false if Document.exists?(event_id: event_id)

          Event.where(id: event_id).delete_all.positive?
        end
      rescue StandardError => e
        failures << Failure.new(id: event_id, error: e.class.name)
        Rails.logger.error("[cleanup] 行事を消せませんでした event_id=#{event_id} #{e.class}: #{e.message}")
        false
      end
    end

    # 操作の記録は書き換えない決まり（AppendOnly）だが、保存期限で消すのはこの処理だけの例外（delete_all は行を読まずに消す）
    def purge_audit_logs
      expired_audit_logs.in_batches(of: 1000).delete_all
    end
  end
end
