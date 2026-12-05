# 部員の一覧と、入部届・退部届の印（GET /api/v1/circles/:circle_id/members）。管理者だけ。
# ?withdrawn=true で退部した人。電話番号は返さない（API 設計 §4）。
#
# 並び：在籍中は学生番号の順（名簿と同じ）。退部した人は、退部が新しい順。
module Api
  module V1
    class MembersController < ApplicationController
      def index
        circle = circle_for_admin!(params[:circle_id])
        scope = circle.memberships.joins(:user)
        scope = if ActiveModel::Type::Boolean.new.cast(params[:withdrawn])
          scope.where.not(withdrawn_at: nil).order(withdrawn_at: :desc, id: :asc)
        else
          scope.active.order(Arel.sql("users.student_id ASC NULLS LAST"), id: :asc)
        end
        memberships, meta = paginate(scope)
        render json: { members: memberships.preload(:user, :officers).map { |membership| member_json(membership) }, **meta }
      end

      private

      def member_json(membership)
        {
          membership_id: membership.id,
          user: user_summary(membership.user),
          roles: membership.officers.map(&:kind),
          joined_at: membership.joined_at,
          withdrawn_at: membership.withdrawn_at,
          entry_form: membership.entry_form,
          withdrawal_form: membership.withdrawal_form
        }
      end
    end
  end
end
