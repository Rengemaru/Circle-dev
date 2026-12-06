# 全体の管理：サークル。全体の管理者だけ。
#   GET   /api/v1/admin/circles               … サークルの一覧。q（名前の一部）、status（active・inactive・all）で絞る。
#                                               今の役員（会計・その他も）を officers に付ける（管理者の指定の画面が1回で読めるように）
#   POST  /api/v1/admin/circles               … サークルを作る（name、short_name、room_number）
#   PATCH /api/v1/admin/circles/:id           … 止める・再開する（status と operator_name）
#   PUT   /api/v1/admin/circles/:id/officers  … 管理者を指定する（officers: [{ user_id, kind }, ...] と operator_name）
#
# 止まっているサークルは「全部の書き込みが 403（全体の管理者も）」が決まり（API 設計 §6）。
# その例外が2つある：
#   - 再開（PATCH で status: active）… 止まっているサークルを動かす、ただ1つの道
#   - 管理者の指定（PUT officers）    … 再開の前に管理者を決められるように、止まっていても通す（API 設計 §6 の案のとおり）
module Api
  module V1
    module Admin
      class CirclesController < BaseController
        include OfficerRows

        STATUSES = Circle.statuses.keys.freeze

        # 名前の順。部員の数と、今の管理者（部長・副部長）と、役員の並び全部（officers）を付ける。
        def index
          status = params[:status].presence || "all"
          return render_invalid([ invalid_detail(:status, :inclusion, "status は active・inactive・all のどれかにしてください") ]) unless (STATUSES + [ "all" ]).include?(status)

          scope = Circle.order(:name, :id)
          scope = scope.where(status: status) unless status == "all"
          q = params[:q].to_s.strip
          scope = scope.where("name ILIKE ?", "%#{Circle.sanitize_sql_like(q)}%") if q.present?
          circles, meta = paginate(scope)
          circles = circles.includes(officers: { membership: :user }).to_a
          counts = Membership.active.where(circle_id: circles.map(&:id)).group(:circle_id).count
          render json: { circles: circles.map { |circle| circle_json(circle, counts.fetch(circle.id, 0)) }, **meta }
        end

        # 作ったばかりのサークルには部員も管理者もいない。管理者は PUT officers で指定する。
        def create
          circle = Circle.new(params.permit(:name, :short_name, :room_number).merge(status: :active))
          saved = Circle.transaction do
            next false unless circle.save

            record_audit("create_circle", circle: circle, target: circle,
                                          detail: { name: circle.name, short_name: circle.short_name, room_number: circle.room_number },
                                          operator_name: params[:operator_name].to_s.strip)
            true
          end
          saved ? render(json: { circle: circle_json(circle, 0) }, status: :created) : render_validation_failed(circle)
        end

        # 止める（status: inactive）・再開する（status: active）。同じ状態にしようとしたら 409。
        def update
          circle = find_circle!(params[:id])
          status = params[:status].to_s
          return render_invalid([ invalid_detail(:status, :inclusion, "status は active（再開する）か inactive（止める）にしてください") ]) unless STATUSES.include?(status)

          operation = require_strong_operation!
          return if operation.nil?

          result = Circle.transaction do
            circle.lock!
            next :unchanged if circle.status == status

            circle.update!(status: status)
            record_audit(status == "inactive" ? "suspend_circle" : "resume_circle", circle: circle, target: circle,
                                                                                   detail: { name: circle.name }, operator_name: operation.operator_name)
            :ok
          end
          if result == :unchanged
            message = status == "inactive" ? "このサークルはすでに止まっています" : "このサークルはすでに活動中です"
            return render_error(:conflict, "status_unchanged", message)
          end

          render json: { circle: circle_json(circle.reload, circle.memberships.active.count) }
        end

        # 管理者を指定する。役員の並びをまとめて入れ替える（形と決まりはサークルの PUT officers と同じ。OfficerChange）。
        # 違いは、人を user_id で選ぶこと。まだ部員でない人は、同時に部員にする（入部申請は要らない。入部届の印は「まだ」）。
        # その人の申請中の入部申請があれば、受理したことにする（部員なのに申請中が残らないように）。
        # 選べるのは、学生番号があり、停止されていない人だけ。
        def officers
          circle = find_circle!(params[:id])
          entries = params.permit(officers: %i[user_id kind])[:officers]
          return render_invalid([ invalid_detail(:officers, :blank, "officers に役員の並びを送ってください") ]) unless entries.is_a?(Array)

          operation = require_strong_operation!
          return if operation.nil?

          users = User.where(id: entries.map { |entry| entry[:user_id].to_s }.select { |id| uuid?(id) }).index_by(&:id)
          details = user_errors(entries, users)
          return render_invalid(details) if details.any?

          change = nil
          applied = Circle.transaction do
            circle.lock!
            added = []
            rows = entries.map do |entry|
              membership = circle.memberships.active.find_by(user_id: entry[:user_id].to_s) || add_member!(circle, users.fetch(entry[:user_id].to_s), added)
              { membership_id: membership.id, kind: entry[:kind] }
            end
            change = OfficerChange.new(circle, rows)
            raise ActiveRecord::Rollback unless change.valid?

            before = officer_audit_rows(circle)
            change.apply!
            circle.officers.reset
            record_audit("assign_officers", circle: circle, target: circle,
                                            detail: { before: before, after: officer_audit_rows(circle), added_membership_ids: added.map(&:id) },
                                            operator_name: operation.operator_name)
            true
          end
          return render_invalid(change.errors.map(&:to_h)) unless applied

          render json: { officers: officers_json(circle) }
        end

        private

        def circle_json(circle, member_count)
          admins = circle.officers.select(&:admin?)
          {
            id: circle.id,
            name: circle.name,
            short_name: circle.short_name,
            room_number: circle.room_number,
            status: circle.status,
            member_count: member_count,
            has_admin: admins.any?,
            admins: admins.map { |officer| { kind: officer.kind, user: user_summary(officer.membership.user) } },
            # 役員の並び全部（部長・副部長・会計・その他。並び順）。形はサークルの GET officers と同じ
            officers: circle.officers.map { |officer| officer_row(officer) },
            created_at: circle.created_at
          }
        end

        def user_errors(entries, users)
          entries.each_with_index.filter_map do |entry, index|
            user = users[entry[:user_id].to_s]
            field = "officers[#{index}].user_id"
            if user.nil? then invalid_detail(field, :not_found, "その利用者はいません")
            elsif user.student_id.nil? then invalid_detail(field, :student_id_required, "学生番号のない人（#{user.name || user.email}）は指定できません")
            elsif user.suspended? then invalid_detail(field, :suspended, "停止中の人（#{user.name}）は指定できません")
            end
          end
        end

        def add_member!(circle, user, added)
          membership = Membership.create!(circle: circle, user: user, joined_at: Time.current, entry_form: :not_yet)
          circle.join_requests.pending.where(user: user).find_each do |request|
            request.update!(status: :accepted, decided_by: current_user, decided_at: Time.current)
          end
          added << membership
          membership
        end

        def uuid?(value) = value.match?(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)
      end
    end
  end
end
