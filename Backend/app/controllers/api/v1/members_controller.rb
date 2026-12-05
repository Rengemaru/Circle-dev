# 部員の一覧と、入部届・退部届の印（GET /api/v1/circles/:circle_id/members）。管理者だけ。
#
# GET /api/v1/circles/:circle_id/members/selectable … 書類の参加者などのチェック欄に出す人。部員
#   返すのは id・学生番号・氏名だけ（電話番号は返さない）。学生番号のない人は載らない。区切らずに全員を返す。
#   ?sources= で、定義ファイルの candidates に書いた出どころをカンマ区切りで指定できる
#   （circle.members・circle.pending_entry・circle.pending_withdrawal。付けなければ circle.members）。
#   在籍中の部員（circle.members）以外の出どころは、管理者だけ（届は管理者だけが作るため）。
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

      SELECTABLE_SOURCES = %w[circle.members circle.pending_entry circle.pending_withdrawal].freeze

      def selectable
        circle = circle_for_member!(params[:circle_id])
        names = params[:sources].to_s.split(",").map(&:strip).reject(&:empty?).presence || [ "circle.members" ]
        return render_invalid([ invalid_detail(:sources, :inclusion, "sources は #{SELECTABLE_SOURCES.join('・')} から選んでください") ]) if (names - SELECTABLE_SOURCES).any?
        raise ApiResponses::Forbidden if names != [ "circle.members" ] && !admin_of?(circle)

        sources = Documents::Sources.new(circle: circle, user: current_user)
        rows = names.flat_map { |name| sources.resolve(name) }.uniq { |row| row["user_id"] }.sort_by { |row| row["student_id"] }
        render json: { members: rows.map { |row| { id: row["user_id"], student_id: row["student_id"], name: row["name"] } } }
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
