# サークルの操作の記録（GET /api/v1/circles/:circle_id/audit_logs）。管理者だけ。新しい順。
#
# 絞り込み：
#   from、to     … 期間。日付（2026-12-01）か日時（ISO 8601）。日付だけのときは日本時間のその日の始まり／終わり
#   action_type  … 種類（accept_join_request など。名前の一覧は Auditing）。
#                  params[:action] は Rails がコントローラーの動作の名前に使うので、別の名前にしてある
#   actor_id     … 誰が
#
# 記録を書き換える・消す経路はない。
module Api
  module V1
    class AuditLogsController < ApplicationController
      DATE_ONLY = /\A\d{4}-\d{2}-\d{2}\z/
      DATE_ZONE = "Asia/Tokyo".freeze

      def index
        circle = circle_for_admin!(params[:circle_id])
        from = parse_time(params[:from], end_of_day: false)
        to = parse_time(params[:to], end_of_day: true)
        invalid = { from: from, to: to }.select { |_name, value| value == :invalid }.keys
        if invalid.any?
          return render_invalid(invalid.map { |name| invalid_detail(name, :invalid, "#{name} は日付（2026-12-01）か日時（ISO 8601）にしてください") })
        end

        scope = circle.audit_logs
        scope = scope.where(created_at: from..) if from
        scope = scope.where(created_at: ..to) if to
        scope = scope.where(action: params[:action_type].to_s) if params[:action_type].present?
        scope = scope.where(actor_id: params[:actor_id].to_s) if params[:actor_id].present?
        logs, meta = paginate(scope.order(created_at: :desc, id: :desc))
        render json: { audit_logs: logs.map { |log| log_json(log) }, **meta }
      end

      private

      def parse_time(value, end_of_day:)
        return nil if value.blank?

        value = value.to_s
        if DATE_ONLY.match?(value)
          day = ActiveSupport::TimeZone[DATE_ZONE].parse(value)
          return end_of_day ? day.end_of_day : day.beginning_of_day
        end
        Time.iso8601(value)
      rescue ArgumentError
        :invalid
      end

      def log_json(log)
        {
          id: log.id,
          action: log.action,
          actor_id: log.actor_id,
          actor_name: log.actor_name,
          operator_name: log.operator_name,
          target_type: log.target_type,
          target_id: log.target_id,
          detail: log.detail,
          created_at: log.created_at
        }
      end
    end
  end
end
