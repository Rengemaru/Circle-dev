# サークルごとのブロック（その人からの入部申請を、管理者の一覧に出さなくする）。管理者だけ。
#   GET    /api/v1/circles/:circle_id/blocks … ブロックの一覧
#   POST   /api/v1/circles/:circle_id/blocks … ブロックする（user_id を送る）
#   DELETE /api/v1/blocks/:id                … ブロックを外す
#
# ブロックされた人には、ブロックされたことを見せない。申請中の申請は消さず、管理者の一覧から隠すだけ。
# 外すと、隠れていた申請がまた一覧に出る。
module Api
  module V1
    class BlocksController < ApplicationController
      def index
        circle = circle_for_admin!(params[:circle_id])
        blocks, meta = paginate(circle.circle_blocks.order(created_at: :desc, id: :desc))
        render json: { blocks: blocks.includes(:user, :blocked_by).map { |block| block_json(block) }, **meta }
      end

      def create
        circle = require_active!(circle_for_admin!(params[:circle_id]))
        user = User.find_by(id: params[:user_id])
        return render_invalid([ invalid_detail(:user_id, :not_found, "その利用者は見つかりません") ]) if user.nil?
        return render_invalid([ invalid_detail(:user_id, :is_member, "在籍中の部員はブロックできません") ]) if user.memberships.active.exists?(circle_id: circle.id)
        return render_error(:conflict, "already_blocked", "すでにブロックしています") if circle.circle_blocks.exists?(user_id: user.id)

        block = CircleBlock.transaction do
          created = circle.circle_blocks.create!(user: user, blocked_by: current_user)
          record_audit("block_user", circle: circle, target: created, detail: { user_id: user.id, user_name: user.name })
          created
        end
        render json: { block: block_json(block) }, status: :created
      end

      def destroy
        block = CircleBlock.find_by(id: params[:id]) || raise(ApiResponses::NotFound)
        circle = require_active!(require_admin_of!(block.circle))
        CircleBlock.transaction do
          record_audit("unblock_user", circle: circle, target: block, detail: { user_id: block.user_id, user_name: block.user.name })
          block.destroy!
        end
        head :no_content
      end

      private

      def block_json(block)
        {
          id: block.id,
          circle_id: block.circle_id,
          user: user_summary(block.user),
          blocked_by_name: block.blocked_by&.name,
          created_at: block.created_at
        }
      end
    end
  end
end
