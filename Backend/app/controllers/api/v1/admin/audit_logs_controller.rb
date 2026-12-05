# 全体の操作の記録（GET /api/v1/admin/audit_logs）。全体の管理者だけ。新しい順。
#
# 絞り込みはサークルの記録と同じ（from、to、action_type、actor_id。AuditLogListing）に加えて：
#   circle_id … そのサークルの記録だけ。none なら、サークルに関係しない記録（利用者の停止、電話番号の表示、設定など）だけ
#
# 記録ごとに circle_name（サークルの今の名前。サークルに関係しない記録は null）を付ける。
module Api
  module V1
    module Admin
      class AuditLogsController < BaseController
        include AuditLogListing

        def index
          scope = AuditLog.all
          if params[:circle_id] == "none"
            scope = scope.where(circle_id: nil)
          elsif params[:circle_id].present?
            scope = scope.where(circle_id: params[:circle_id].to_s)
          end
          scope = filter_audit_logs(scope)
          return if scope.nil?

          logs, meta = paginate(scope)
          logs = logs.includes(:circle).to_a
          render json: { audit_logs: logs.map { |log| audit_log_json(log).merge(circle_id: log.circle_id, circle_name: log.circle&.name) }, **meta }
        end
      end
    end
  end
end
