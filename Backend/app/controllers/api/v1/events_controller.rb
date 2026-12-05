# 行事（行事の申請を作ると1つできる。報告書・会計報告は、申請が確定した行事から作る）。
#   GET /api/v1/circles/:circle_id/events                  … 行事の一覧。部員
#   GET /api/v1/circles/:circle_id/events?reportable=true  … 報告を作れる行事（申請が確定ずみで、報告がまだ）。部員
#
# 並びは、開始が新しい順（開始が決まっていない行事は最後）。name・start_at・end_at は、申請を確定したときの写し。
# 行事ごとに、申請と報告書の書類（id と状態）を付ける。報告書がまだなければ report は null。
module Api
  module V1
    class EventsController < ApplicationController
      def index
        circle = circle_for_member!(params[:circle_id])
        scope = circle.events
        if ActiveModel::Type::Boolean.new.cast(params[:reportable])
          applications = circle.documents.where(kind: DocumentKind.ids_linked("new")).where.not(confirmed_at: nil)
          reports = circle.documents.where(kind: DocumentKind.ids_linked("confirmed")).where.not(event_id: nil)
          scope = scope.where(id: applications.select(:event_id)).where.not(id: reports.select(:event_id))
        end
        events, meta = paginate(scope.order(Arel.sql("events.start_at DESC NULLS LAST"), created_at: :desc, id: :asc))
        render json: { events: events.includes(:documents).map { |event| event_json(event) }, **meta }
      end

      private

      def event_json(event)
        application = event.application
        report = event.report
        {
          id: event.id,
          name: event.name,
          start_at: event.start_at,
          end_at: event.end_at,
          application: document_ref(application),
          report: document_ref(report),
          reportable: application&.confirmed? == true && report.nil?
        }
      end

      def document_ref(document)
        document && { id: document.id, kind: document.kind, status: document.confirmed? ? "confirmed" : "draft", confirmed_at: document.confirmed_at }
      end
    end
  end
end
