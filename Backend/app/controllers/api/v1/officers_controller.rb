# 役員。管理者だけ。
#   GET /api/v1/circles/:circle_id/officers … 役員の一覧
#   PUT /api/v1/circles/:circle_id/officers … 役員をまとめて入れ替える（officers: [{ membership_id, kind }, ...]）
#
# 入れ替えは押した時点で効く（権限は officers の表から毎回引くので、次の操作から切り替わる）。
# 決まりは OfficerChange にまとめてある（部長・副部長が0人になる入れ替えは 422、など）。
# 全体の管理者が部員でない人も含めて指定するのは PUT /api/v1/admin/circles/:id/officers。
module Api
  module V1
    class OfficersController < ApplicationController
      include OfficerRows

      def index
        circle = circle_for_admin!(params[:circle_id])
        render json: { officers: officers_json(circle) }
      end

      def update
        circle = require_active!(circle_for_admin!(params[:circle_id]))
        entries = params.permit(officers: %i[membership_id kind])[:officers]
        return render_invalid([ invalid_detail(:officers, :blank, "officers に役員の並びを送ってください") ]) unless entries.is_a?(Array)

        change = OfficerChange.new(circle, entries)
        applied = Circle.transaction do
          circle.lock! # 2人が同時に入れ替えても、片方ずつ進むようにする
          next false unless change.valid?

          before = officer_audit_rows(circle)
          change.apply!
          circle.officers.reset
          record_audit("change_officers", circle: circle, target: circle, detail: { before: before, after: officer_audit_rows(circle) })
          true
        end
        return render_invalid(change.errors.map(&:to_h)) unless applied

        render json: { officers: officers_json(circle) }
      end
    end
  end
end
