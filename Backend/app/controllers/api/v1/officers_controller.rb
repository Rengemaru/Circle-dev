# 役員。管理者だけ。
#   GET /api/v1/circles/:circle_id/officers … 役員の一覧
#   PUT /api/v1/circles/:circle_id/officers … 役員をまとめて入れ替える（officers: [{ membership_id, kind }, ...]）
#
# 入れ替えは押した時点で効く（権限は officers の表から毎回引くので、次の操作から切り替わる）。
# 決まりは OfficerChange にまとめてある（部長・副部長が0人になる入れ替えは 422、など）。
module Api
  module V1
    class OfficersController < ApplicationController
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

          before = audit_rows(circle)
          change.apply!
          circle.officers.reset
          record_audit("change_officers", circle: circle, target: circle, detail: { before: before, after: audit_rows(circle) })
          true
        end
        return render_invalid(change.errors.map(&:to_h)) unless applied

        render json: { officers: officers_json(circle) }
      end

      private

      def officers_json(circle)
        circle.officers.includes(membership: :user).map do |officer|
          {
            id: officer.id,
            kind: officer.kind,
            title: officer.title,
            position: officer.position,
            membership_id: officer.membership_id,
            user: user_summary(officer.membership.user)
          }
        end
      end

      def audit_rows(circle)
        circle.officers.includes(membership: :user).map do |officer|
          { kind: officer.kind, membership_id: officer.membership_id, user_id: officer.membership.user_id,
            user_name: officer.membership.user.name }
        end
      end
    end
  end
end
