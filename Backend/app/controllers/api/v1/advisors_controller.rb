# 顧問（ログインしない。サークルごとに複数）。
#   GET    /api/v1/circles/:circle_id/advisors … 顧問の一覧。部員
#   POST   /api/v1/circles/:circle_id/advisors … 顧問を足す。管理者
#   PATCH  /api/v1/advisors/:id                … 顧問を直す。管理者
#   DELETE /api/v1/advisors/:id                … 顧問を外す。管理者
#
# 顧問の電話番号は、管理者（と全体の管理者）にだけ返す。一般の部員には氏名と職名だけ。
# 操作の記録にも電話番号は書かない。
module Api
  module V1
    class AdvisorsController < ApplicationController
      def index
        circle = circle_for_member!(params[:circle_id])
        with_phone = admin_of?(circle)
        render json: { advisors: circle.advisors.map { |advisor| advisor_json(advisor, with_phone: with_phone) } }
      end

      def create
        circle = require_active!(circle_for_admin!(params[:circle_id]))
        advisor = circle.advisors.new(advisor_params)
        advisor.position = circle.advisors.maximum(:position).to_i + 1 unless params.key?(:position)
        saved = Advisor.transaction do
          next false unless advisor.save

          record_audit("add_advisor", circle: circle, target: advisor, detail: { name: advisor.name, title: advisor.title })
          true
        end
        saved ? render(json: { advisor: advisor_json(advisor, with_phone: true) }, status: :created) : render_validation_failed(advisor)
      end

      def update
        advisor = find_advisor_for_admin!
        advisor.assign_attributes(advisor_params)
        changed = advisor.changed
        saved = Advisor.transaction do
          next false unless advisor.save

          record_audit("update_advisor", circle: advisor.circle, target: advisor, detail: { name: advisor.name, changed: changed }) if changed.any?
          true
        end
        saved ? render(json: { advisor: advisor_json(advisor, with_phone: true) }) : render_validation_failed(advisor)
      end

      def destroy
        advisor = find_advisor_for_admin!
        Advisor.transaction do
          record_audit("remove_advisor", circle: advisor.circle, target: advisor, detail: { name: advisor.name, title: advisor.title })
          advisor.destroy!
        end
        head :no_content
      end

      private

      def find_advisor_for_admin!
        advisor = Advisor.find_by(id: params[:id]) || raise(ApiResponses::NotFound)
        require_active!(require_admin_of!(advisor.circle)) # 直す・外す、はどちらも書き込み
        advisor
      end

      def advisor_params
        params.permit(:name, :title, :phone, :position)
      end

      def advisor_json(advisor, with_phone:)
        json = { id: advisor.id, circle_id: advisor.circle_id, name: advisor.name, title: advisor.title, position: advisor.position }
        json[:phone] = advisor.phone if with_phone
        json
      end
    end
  end
end
