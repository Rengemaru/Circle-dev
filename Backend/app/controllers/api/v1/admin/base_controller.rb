# 全体の管理（/api/v1/admin/...）の共通の部品。全体の管理者（設定 SUPER_ADMIN_EMAILS の人）だけが通る。
# ほかの人には 403（forbidden）。ログインしていない人の 401 と、停止中の人の 403 は Authentication が先に返す。
#
# 強い操作（サークルを止める・再開する、管理者の指定、利用者の停止・再開、電話番号の表示）は、
# 操作した人の名前（operator_name）が要る。全体の管理者は執行部の共用アドレスで、記録に誰がやったかが残らないため
# （要件メモ §2、API 設計 §5）。空なら 422。名前は操作の記録（audit_logs.operator_name）に残す。
module Api
  module V1
    module Admin
      class BaseController < ApplicationController
        OPERATOR_NAME_MAX = 50
        REASON_MAX = 500

        StrongOperation = Data.define(:operator_name, :reason)

        before_action :require_super_admin!

        private

        # 強い操作の名前（と、reason: true なら理由）を確かめる。
        # 足りなければ 422（details に足りない項目を全部）を返して nil。
        def require_strong_operation!(reason: false)
          operator_name = params[:operator_name].to_s.strip
          given_reason = params[:reason].to_s.strip
          details = []
          details << text_detail(:operator_name, operator_name, OPERATOR_NAME_MAX, "操作した人の名前")
          details << text_detail(:reason, given_reason, REASON_MAX, "理由") if reason
          details.compact!
          return StrongOperation.new(operator_name: operator_name, reason: reason ? given_reason : nil) if details.empty?

          render_invalid(details)
          nil
        end

        def text_detail(field, value, max, label)
          return invalid_detail(field, :blank, "#{label}を書いてください") if value.empty?

          invalid_detail(field, :too_long, "#{label}は#{max}文字以内で書いてください") if value.length > max
        end
      end
    end
  end
end
