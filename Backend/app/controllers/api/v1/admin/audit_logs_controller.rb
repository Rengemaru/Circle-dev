# 全体の操作の記録。全体の管理者だけ。
#   GET /api/v1/admin/audit_logs         … 記録の一覧。新しい順
#   GET /api/v1/admin/audit_logs/actors  … 「誰が」で絞るための一覧（記録に出てくる人。退部・停止した人も入る）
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

        # 記録に一度でも出てくる人（actor_id ごとに1行）。名前は、その人の一番新しい記録の actor_name。
        # 名前の順（同じ名前は id の順）。count はその人の記録の数。
        def actors
          rows = AuditLog.where.not(actor_id: nil).group(:actor_id)
                         .pluck(:actor_id, Arel.sql("(ARRAY_AGG(actor_name ORDER BY created_at DESC, id DESC))[1]"), Arel.sql("COUNT(*)"))
          actors = rows.map { |id, name, count| { id: id, name: name, count: count } }.sort_by { |row| [ row[:name].to_s, row[:id] ] }
          render json: { actors: actors }
        end
      end
    end
  end
end
