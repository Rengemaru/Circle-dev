# 誰でも読める設定（GET /api/v1/settings）。ログインした人なら誰でも。
# 今は保存期限の年数だけ（サークルの操作の記録の画面や、プロフィールの説明に出すため）。秘密の値は入れない。
# 変えるのは全体の管理者だけ（PATCH /api/v1/admin/settings）。
module Api
  module V1
    class SettingsController < ApplicationController
      def show
        render json: { settings: { retention_years: Setting.retention_years } }
      end
    end
  end
end
