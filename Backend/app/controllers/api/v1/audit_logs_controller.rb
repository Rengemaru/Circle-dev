# サークルの操作の記録（GET /api/v1/circles/:circle_id/audit_logs）。管理者だけ。新しい順。
# 絞り込み（from、to、action_type、actor_id）は AuditLogListing。全体の分は Admin::AuditLogsController。
#
# 記録を書き換える・消す経路はない。
module Api
  module V1
    class AuditLogsController < ApplicationController
      include AuditLogListing

      def index
        circle = circle_for_admin!(params[:circle_id])
        scope = filter_audit_logs(circle.audit_logs)
        return if scope.nil?

        logs, meta = paginate(scope)
        render json: { audit_logs: logs.map { |log| audit_log_json(log) }, **meta }
      end
    end
  end
end
