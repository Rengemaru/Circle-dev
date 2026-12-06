# 書類の種類（書類のまとまりの定義ファイル）。
#   GET /api/v1/circles/:circle_id/document_kinds        … 自分が作れる書類の種類。部員
#   GET /api/v1/circles/:circle_id/document_kinds/:kind  … その種類の定義ファイルの中身（画面を組み立てるため）。部員
#                                                          ?version= で版を指定できる（v2 か 2。付けなければ一番新しい版）
#
# 管理者だけが作れる種類は、一般の部員には一覧に出さず、開こうとしても 404。
module Api
  module V1
    class DocumentKindsController < ApplicationController
      def index
        circle = circle_for_member!(params[:circle_id])
        role = role_in(circle)
        kinds = DocumentKind.all.select { |kind| kind.visible_to?(role) }
        render json: { document_kinds: kinds.map { |kind| kind_json(kind) } }
      end

      def show
        circle = circle_for_member!(params[:circle_id])
        kind = DocumentKind.find(params[:kind], params[:version].presence)
        raise ApiResponses::NotFound unless kind&.visible_to?(role_in(circle))

        render json: { document_kind: kind_json(kind).merge(latest_version: DocumentKind.latest_version(kind.id), definition: kind.data) }
      end

      private

      # event … 行事とのつながり。"new"（作ると行事が1つできる＝行事の申請）、"confirmed"（申請が確定した行事から作る＝報告書）、
      #         null（行事と関係ない）。報告書は event_id を付けて作る
      def kind_json(kind)
        { kind: kind.id, name: kind.name, description: kind.description, version: kind.version, who_can_create: kind.who_can_create,
          event: kind.event_link }
      end
    end
  end
end
