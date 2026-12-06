# 全体の管理：利用者。全体の管理者だけ。
#   GET  /api/v1/admin/users                 … 利用者の一覧。q（氏名・学生番号・メールアドレスの一部）、status（active・suspended・all）、
#                                              assignable=true（管理者に指定できる人＝学生番号があり、停止されていない人だけ）
#   POST /api/v1/admin/users/:id/suspend     … 停止する（reason と operator_name）
#   POST /api/v1/admin/users/:id/resume      … 再開する（operator_name）
#   POST /api/v1/admin/users/:id/phone_views … 電話番号を見る（reason と operator_name）。見たことが操作の記録に残る
#
# 一覧には電話番号を入れない（API 設計 §4。電話番号を返すのは /me、書類の中、phone_views の3か所だけ）。
# 電話番号を「見る」のに POST を使うのは、見たこと自体を記録に書き込むため。記録には番号そのものは書かない。
# 停止の理由は、利用者の表に列がないので、操作の記録（detail.reason）にだけ残す。
module Api
  module V1
    module Admin
      class UsersController < BaseController
        STATUSES = %w[active suspended all].freeze

        # 学生番号の順（学生番号のない人は最後に、メールアドレスの順）。
        def index
          status = params[:status].presence || "all"
          return render_invalid([ invalid_detail(:status, :inclusion, "status は active・suspended・all のどれかにしてください") ]) unless STATUSES.include?(status)

          scope = User.order(Arel.sql("student_id ASC NULLS LAST"), :email, :id)
          scope = scope.where(suspended_at: nil) if status == "active"
          scope = scope.where.not(suspended_at: nil) if status == "suspended"
          # 管理者の指定で選べる人（CirclesController#officers の user_errors と同じ決まり）
          scope = scope.where.not(student_id: nil).where(suspended_at: nil) if ActiveModel::Type::Boolean.new.cast(params[:assignable])
          q = params[:q].to_s.strip
          if q.present?
            pattern = "%#{User.sanitize_sql_like(q)}%"
            scope = scope.where("name ILIKE :q OR student_id LIKE :q OR email ILIKE :q", q: pattern)
          end
          users, meta = paginate(scope)
          users = users.includes(memberships: %i[circle officers]).to_a
          render json: { users: users.map { |user| admin_user_json(user) }, **meta }
        end

        # 全体の管理者のアカウントは止められない（止めると、再開できる人がいなくなるため）。
        def suspend
          user = find_user!
          operation = require_strong_operation!(reason: true)
          return if operation.nil?
          return render_error(:unprocessable_entity, "super_admin", "全体の管理者のアカウントは停止できません") if user.super_admin?

          change_suspension(user, suspend: true, operation: operation)
        end

        def resume
          user = find_user!
          operation = require_strong_operation!
          return if operation.nil?

          change_suspension(user, suspend: false, operation: operation)
        end

        def phone_view
          user = find_user!
          operation = require_strong_operation!(reason: true)
          return if operation.nil?

          AuditLog.transaction do
            record_audit("view_phone", circle: nil, target: user, detail: { user_name: user.name, student_id: user.student_id, reason: operation.reason },
                                       operator_name: operation.operator_name)
          end
          render json: { user: user_summary(user), phone: user.phone }
        end

        private

        def find_user!
          User.find_by(id: params[:id]) || raise(ApiResponses::NotFound)
        end

        # 停止・再開。すでにその状態なら 409。停止中の人は次の操作から 403 になる（Authentication が毎回 DB で確かめる）。
        def change_suspension(user, suspend:, operation:)
          result = User.transaction do
            user.lock!
            next :unchanged if user.suspended? == suspend

            user.update!(suspended_at: suspend ? Time.current : nil)
            detail = { user_name: user.name, student_id: user.student_id }
            detail[:reason] = operation.reason if suspend
            record_audit(suspend ? "suspend_user" : "resume_user", circle: nil, target: user, detail: detail, operator_name: operation.operator_name)
            :ok
          end
          if result == :unchanged
            return render_error(:conflict, suspend ? "already_suspended" : "not_suspended",
                                suspend ? "この利用者はすでに停止されています" : "この利用者は停止されていません")
          end

          render json: { user: admin_user_json(user.reload) }
        end

        def admin_user_json(user)
          {
            id: user.id,
            email: user.email,
            student_id: user.student_id,
            name: user.name,
            registered: user.registered?,
            super_admin: user.super_admin?,
            suspended: user.suspended?,
            suspended_at: user.suspended_at,
            circles: user.memberships.select(&:active?).map do |membership|
              { id: membership.circle_id, name: membership.circle.name, roles: membership.officers.map(&:kind) }
            end,
            created_at: user.created_at
          }
        end
      end
    end
  end
end
