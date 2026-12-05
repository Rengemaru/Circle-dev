# サークル。
#   GET   /api/v1/circles?q=          … 入部申請のためのサークル一覧（名前だけ）。誰でも
#   GET   /api/v1/circles/:circle_id  … サークルの設定（団体名、略称、部室番号）。部員
#   PATCH /api/v1/circles/:circle_id  … 部室番号と略称を直す。管理者
#
# 団体名と、止める・再開するは全体の管理（/admin/circles）でやる。ここでは変えられない。
module Api
  module V1
    class CirclesController < ApplicationController
      # 活動中のサークルだけを、名前の順に返す。q は名前の一部。
      def index
        scope = Circle.active.order(:name, :id)
        q = params[:q].to_s.strip
        scope = scope.where("name ILIKE ?", "%#{Circle.sanitize_sql_like(q)}%") if q.present?
        circles, meta = paginate(scope)
        render json: { circles: circles.map { |circle| { id: circle.id, name: circle.name } }, **meta }
      end

      def show
        circle = circle_for_member!(params[:circle_id])
        render json: { circle: circle_json(circle) }
      end

      def update
        circle = require_active!(circle_for_admin!(params[:circle_id]))
        circle.assign_attributes(params.permit(:room_number, :short_name))
        changes = circle.changes.transform_values { |before, after| { before: before, after: after } }
        saved = Circle.transaction do
          next false unless circle.save

          record_audit("update_circle", circle: circle, target: circle, detail: { changes: changes }) if changes.any?
          true
        end
        saved ? render(json: { circle: circle_json(circle) }) : render_validation_failed(circle)
      end

      private

      def circle_json(circle)
        {
          id: circle.id,
          name: circle.name,
          short_name: circle.short_name,
          room_number: circle.room_number,
          status: circle.status
        }
      end
    end
  end
end
