# 所属への操作。管理者だけ。
#   POST /api/v1/memberships/:id/withdraw                         … 退部にする
#   POST /api/v1/circles/:circle_id/memberships/mark_submitted    … 選んだ人の入部届（か退部届）をまとめて「提出ずみ」にする
module Api
  module V1
    class MembershipsController < ApplicationController
      FORMS = { "entry" => :entry_form, "withdrawal" => :withdrawal_form }.freeze

      # 押した時点でサークルから外れ、「退部届がまだ」の印が付く。役員だった人は役員からも外れる。
      # 退部で部長・副部長が0人になることは止めない（全体の管理者が指定し直す。Officer のコメントを参照）。
      def withdraw
        membership = Membership.find_by(id: params[:id]) || raise(ApiResponses::NotFound)
        circle = require_active!(require_admin_of!(membership.circle))

        result = Membership.transaction do
          membership.lock!
          next :already_withdrawn unless membership.active?

          removed_roles = membership.officers.map(&:kind)
          membership.officers.destroy_all
          membership.update!(withdrawn_at: Time.current, withdrawal_form: :not_yet)
          record_audit("withdraw_member", circle: circle, target: membership,
                                          detail: { user_id: membership.user_id, user_name: membership.user.name, removed_roles: removed_roles })
          :ok
        end
        return render_error(:conflict, "already_withdrawn", "すでに退部になっています") unless result == :ok

        render json: { membership: membership_json(membership) }
      end

      # form は entry（入部届）か withdrawal（退部届）。membership_ids は所属の ID の並び。
      # 1つでもこのサークルの所属でないもの、退部届なのに在籍中の人が入っていたら、何も変えずに 422。
      def mark_submitted
        circle = require_active!(circle_for_admin!(params[:circle_id]))
        column = FORMS[params[:form].to_s]
        ids = Array(params[:membership_ids]).map(&:to_s).uniq
        return render_invalid([ invalid_detail(:form, :inclusion, "form は entry か withdrawal にしてください") ]) if column.nil?
        return render_invalid([ invalid_detail(:membership_ids, :blank, "部員を1人以上選んでください") ]) if ids.empty?

        memberships = circle.memberships.where(id: ids).to_a
        return render_invalid([ invalid_detail(:membership_ids, :not_found, "このサークルの部員でない人が入っています") ]) if memberships.size != ids.size
        if column == :withdrawal_form && memberships.any?(&:active?)
          return render_invalid([ invalid_detail(:membership_ids, :not_withdrawn, "在籍中の人は退部届を「提出ずみ」にできません") ])
        end

        Membership.transaction do
          memberships.each { |membership| membership.update!(column => :submitted) }
          record_audit("mark_submitted", circle: circle, detail: { form: params[:form].to_s, membership_ids: memberships.map(&:id) })
        end
        render json: { memberships: memberships.map { |membership| membership_json(membership) } }
      end

      private

      def membership_json(membership)
        {
          membership_id: membership.id,
          user: user_summary(membership.user),
          joined_at: membership.joined_at,
          withdrawn_at: membership.withdrawn_at,
          entry_form: membership.entry_form,
          withdrawal_form: membership.withdrawal_form
        }
      end
    end
  end
end
