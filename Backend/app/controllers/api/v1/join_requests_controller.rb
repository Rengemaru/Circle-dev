# 入部申請。
#   POST   /api/v1/circles/:circle_id/join_requests … 入部申請する。誰でも（学生番号のない人は 403）
#   GET    /api/v1/circles/:circle_id/join_requests … 入部申請の一覧（回数つき）。管理者
#   POST   /api/v1/join_requests/:id/accept         … 受理。管理者
#   POST   /api/v1/join_requests/:id/reject         … 却下。管理者
#   DELETE /api/v1/join_requests/:id                … 入部申請の履歴を消す。管理者
#
# ブロック中の人の申請は、受け付けたように返す。本人には「申請中」と見え（GET /me）、
# 管理者の一覧と件数には出ない。管理者が受理・却下・削除しようとしても 404（JoinRequest.visible_to_admins）。
module Api
  module V1
    class JoinRequestsController < ApplicationController
      STATUSES = JoinRequest.statuses.keys.freeze

      # ?status= で絞る（pending・accepted・rejected・all）。何も付けなければ申請中だけ。新しい順。
      def index
        circle = circle_for_admin!(params[:circle_id])
        status = params[:status].presence || "pending"
        return render_invalid([ invalid_detail(:status, :inclusion, "status は pending・accepted・rejected・all のどれかにしてください") ]) unless (STATUSES + [ "all" ]).include?(status)

        scope = circle.join_requests.visible_to_admins
        scope = scope.where(status: status) unless status == "all"
        requests, meta = paginate(scope.order(created_at: :desc, id: :desc))
        requests = requests.includes(:user, :decided_by).to_a
        attempts = attempts_for(circle, requests)
        render json: { join_requests: requests.map { |request| admin_json(request, attempts[request.id]) }, **meta }
      end

      def create
        user = current_user
        return render_error(:forbidden, "student_id_required", "学生番号のないアカウントは入部申請できません") if user.student_id.nil?
        return render_error(:forbidden, "not_registered", "先に初回登録をしてください") unless user.registered?

        circle = require_active!(find_circle!(params[:circle_id]))
        return render_error(:conflict, "already_member", "すでにこのサークルの部員です") if user.memberships.active.exists?(circle_id: circle.id)
        return render_error(:conflict, "already_requested", "すでに申請中です") if user.join_requests.pending.exists?(circle_id: circle.id)

        request = circle.join_requests.create!(user: user, status: :pending)
        render json: { join_request: applicant_json(request) }, status: :created
      end

      # 受理すると部員になり、「入部届がまだ」の印が付く。
      def accept
        request = find_request_for_admin!
        result = JoinRequest.transaction do
          request.lock!
          next :already_decided unless request.pending?
          next :already_member if Membership.active.exists?(circle_id: request.circle_id, user_id: request.user_id)

          membership = Membership.create!(circle: request.circle, user: request.user, joined_at: Time.current, entry_form: :not_yet)
          request.update!(status: :accepted, decided_by: current_user, decided_at: Time.current)
          record_audit("accept_join_request", circle: request.circle, target: request,
                                              detail: { user_id: request.user_id, user_name: request.user.name, membership_id: membership.id })
          membership
        end
        return render_decision_conflict(result) if result.is_a?(Symbol)

        render json: { join_request: admin_json(request, attempts_for(request.circle, [ request ])[request.id]), membership_id: result.id }
      end

      def reject
        request = find_request_for_admin!
        result = JoinRequest.transaction do
          request.lock!
          next :already_decided unless request.pending?

          request.update!(status: :rejected, decided_by: current_user, decided_at: Time.current)
          record_audit("reject_join_request", circle: request.circle, target: request,
                                              detail: { user_id: request.user_id, user_name: request.user.name })
          :ok
        end
        return render_decision_conflict(result) unless result == :ok

        render json: { join_request: admin_json(request, attempts_for(request.circle, [ request ])[request.id]) }
      end

      # 消せるのは、受理か却下が済んだ申請（履歴）だけ。消すと「何回目」が数え直される。
      def destroy
        request = find_request_for_admin!
        return render_error(:conflict, "pending_request", "申請中の申請は消せません。先に受理か却下をしてください") if request.pending?

        JoinRequest.transaction do
          record_audit("delete_join_request", circle: request.circle, target: request,
                                              detail: { user_id: request.user_id, status: request.status })
          request.destroy!
        end
        head :no_content
      end

      private

      def find_request_for_admin!
        request = JoinRequest.find_by(id: params[:id]) || raise(ApiResponses::NotFound)
        require_admin_of!(request.circle)
        # ブロック中の人の申請は、管理者にも「ない」ものとして扱う
        raise ApiResponses::NotFound unless JoinRequest.visible_to_admins.exists?(id: request.id)

        require_active!(request.circle) # 受理・却下・履歴を消す、はどれも書き込み

        request
      end

      def render_decision_conflict(result)
        case result
        when :already_member then render_error(:conflict, "already_member", "すでにこのサークルの部員です")
        else render_error(:conflict, "already_decided", "すでに受理か却下が済んでいます")
        end
      end

      # 「何回目」の申請か。同じ人から同じサークルへの申請を、古い順に数える（消した履歴は数えない）。
      def attempts_for(circle, requests)
        history = circle.join_requests.where(user_id: requests.map(&:user_id).uniq)
                        .order(:created_at, :id).pluck(:id, :user_id).group_by(&:last)
        requests.to_h do |request|
          [ request.id, history.fetch(request.user_id, []).index { |id, _user_id| id == request.id }.to_i + 1 ]
        end
      end

      def admin_json(request, attempt)
        {
          id: request.id,
          circle_id: request.circle_id,
          status: request.status,
          attempt: attempt,
          user: user_summary(request.user),
          decided_by_name: request.decided_by&.name,
          decided_at: request.decided_at,
          created_at: request.created_at
        }
      end

      # 申請した本人に返す形（GET /me の join_requests と同じ項目）。
      def applicant_json(request)
        { id: request.id, circle_id: request.circle_id, circle_name: request.circle.name, status: request.status,
          created_at: request.created_at }
      end
    end
  end
end
