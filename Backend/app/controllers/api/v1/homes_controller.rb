# サークルのホーム（GET /api/v1/circles/:circle_id/home）。部員。
#
# 返すもの（画面の一覧と流れ §5「ホームに入れるもの」。自分の情報は GET /me）：
#   todos           … やること。判定はここでやり、画面は並べるだけ（API 設計 §3）。やることがなければ空の並び
#   drafts          … 作成中の書類（確定していない書類）。更新が新しい順に5件まで。drafts_total は全部の件数
#   recent_activity … 最近の動き（誰が、どの書類を、保存か確定したか）。新しい順に4件まで
#
# やることの中身（役割で変わる）：
#   部長・副部長（と全体の管理者）
#     join_requests    入部申請の件数（ブロック中の人の申請は数えない）
#     entry_forms      入部届がまだの人数（在籍中で、入部届の印が「まだ」）
#     withdrawal_forms 退部届がまだの人数（退部した人で、退部届の印が「まだ」）
#   全員
#     event_report            終わった行事で、報告がまだのもの。申請が確定ずみで、終了日時が過ぎ、
#                             報告書がないか確定していない行事（開発者の決定・2026-12-06）。終了が古い順
#     unconfirmed_application 確定していない行事の申請。日に関係なく全部出す（開発者の決定・2026-12-06）。
#                             行事の開始が近い順。開始が過ぎたものはその後ろ（過ぎたのが最近の順）、日が未入力のものは最後
#   件数のものは、0件なら出さない。
#
# 管理者だけが作れる種類の書類（届など）は、一般の部員には作成中の書類にも最近の動きにも出さない（API 設計 §4）。
module Api
  module V1
    class HomesController < ApplicationController
      include DocumentAccess

      DRAFT_LIMIT = 5
      ACTIVITY_LIMIT = 4

      def show
        circle = circle_for_member!(params[:circle_id])
        role = role_in(circle)
        kinds = DocumentKind.all.select { |kind| kind.visible_to?(role) }.index_by(&:id)
        drafts_scope = circle.documents.where(kind: kinds.keys, confirmed_at: nil)
        drafts = drafts_scope.order(updated_at: :desc, id: :asc).limit(DRAFT_LIMIT).includes(:created_by, :event).to_a
        render json: {
          circle: { id: circle.id, name: circle.name, status: circle.status },
          role: role.to_s,
          todos: admin_todos(circle, role) + event_report_todos(circle, kinds) + application_todos(circle, kinds),
          drafts: drafts.map { |document| document_summary(document, kinds[document.kind], latest_contents(drafts)[document.id]&.dig("event_name")) },
          drafts_total: drafts_scope.count,
          recent_activity: recent_activity(circle, kinds)
        }
      end

      private

      def admin_todos(circle, role)
        return [] unless %i[admin super_admin].include?(role)

        counts = {
          "join_requests" => circle.join_requests.pending.visible_to_admins.count,
          "entry_forms" => circle.memberships.active.entry_form_not_yet.count,
          "withdrawal_forms" => circle.memberships.where.not(withdrawn_at: nil).withdrawal_form_not_yet.count
        }
        counts.select { |_type, count| count.positive? }.map { |type, count| { type: type, count: count } }
      end

      def event_report_todos(circle, kinds)
        report_kinds = DocumentKind.ids_linked("confirmed") & kinds.keys
        return [] if report_kinds.empty?

        confirmed_applications = circle.documents.where(kind: DocumentKind.ids_linked("new")).where.not(confirmed_at: nil)
        events = circle.events.where(id: confirmed_applications.select(:event_id)).where(end_at: ...Time.current)
                       .includes(:documents).order(:end_at, :id).to_a
        events.filter_map do |event|
          report = event.report
          next if report&.confirmed?

          { type: "event_report", event: event_json(event), report: report && { id: report.id, kind: report.kind, status: "draft" } }
        end
      end

      def application_todos(circle, kinds)
        application_kinds = DocumentKind.ids_linked("new") & kinds.keys
        documents = circle.documents.where(kind: application_kinds, confirmed_at: nil).includes(:event).to_a
        contents = latest_contents(documents)
        now = Time.current
        rows = documents.map do |document|
          data = document.autosave.presence || contents[document.id] || {}
          start_at = Documents::Calculations.time(data["start_at"]) || document.event&.start_at
          { document: document, start_at: start_at, title: data["event_name"].presence || kinds[document.kind]&.name }
        end
        rows.sort_by { |row| application_order(row, now) }.map do |row|
          document = row[:document]
          { type: "unconfirmed_application", document: { id: document.id, kind: document.kind, title: row[:title] },
            event_id: document.event_id, start_at: row[:start_at] }
        end
      end

      # 並びの鍵：[ まとまり（0 これから、1 過ぎた、2 日が未入力）, まとまりの中の順 ]
      def application_order(row, now)
        start_at = row[:start_at]
        return [ 2, -row[:document].updated_at.to_f ] if start_at.nil?

        start_at >= now ? [ 0, start_at.to_f ] : [ 1, -start_at.to_f ]
      end

      def recent_activity(circle, kinds)
        versions = DocumentVersion.joins(:document).where(documents: { circle_id: circle.id, kind: kinds.keys })
                                  .order(created_at: :desc, id: :desc).limit(ACTIVITY_LIMIT).includes(:document).to_a
        versions.map do |version|
          document = version.document
          kind = kinds[document.kind]
          {
            document: { id: document.id, kind: document.kind, kind_name: kind&.name, title: version.content["event_name"].presence || kind&.name },
            number: version.number,
            kind: version.kind,
            message: version.message,
            author: { id: version.author_id, name: version.author_name },
            created_at: version.created_at
          }
        end
      end

      def event_json(event)
        { id: event.id, name: event.name, start_at: event.start_at, end_at: event.end_at }
      end

      # 書類の ID → 最後の版の記入内容のうち、ホームで使う項目（行事名と開始日時）
      def latest_contents(documents)
        @latest_contents ||= {}
        missing = documents.map(&:id) - @latest_contents.keys
        if missing.any?
          rows = DocumentVersion.where(document_id: missing).order(:document_id, number: :desc)
                                .pluck(Arel.sql("DISTINCT ON (document_id) document_id"), Arel.sql("content->>'event_name'"), Arel.sql("content->>'start_at'"))
          rows.each { |id, name, start_at| @latest_contents[id] = { "event_name" => name, "start_at" => start_at } }
        end
        @latest_contents
      end
    end
  end
end
