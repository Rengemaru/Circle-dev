# 全体の管理：設定。全体の管理者だけ。
#   GET   /api/v1/admin/settings … 設定を見る
#   PATCH /api/v1/admin/settings … 保存期限の年数を変える（retention_years。1〜100 の整数）
#
# 今の設定は保存期限の年数だけ（全体の管理者の欄は作らない。画面の一覧と流れ §8）。
# 年数を変えても、今は何も消えない（期限を過ぎた書類の自動削除は後のタスク）。
# 強い操作ではないので operator_name は要らない（送られたら記録に残す）。
module Api
  module V1
    module Admin
      class SettingsController < BaseController
        def show
          render json: { settings: settings_json }
        end

        def update
          years = parse_years(params[:retention_years])
          if years.nil?
            return render_invalid([ invalid_detail(:retention_years, :invalid,
                                                   "保存期限の年数は#{Setting::RETENTION_YEARS_RANGE.min}〜#{Setting::RETENTION_YEARS_RANGE.max}の整数にしてください") ])
          end

          Setting.transaction do
            before = Setting.retention_years
            setting = Setting.lock.find_or_initialize_by(key: Setting::RETENTION_YEARS)
            setting.update!(value: years.to_s)
            if before != years
              record_audit("update_settings", circle: nil, detail: { retention_years: { before: before, after: years } },
                                              operator_name: params[:operator_name].to_s.strip)
            end
          end
          render json: { settings: settings_json }
        end

        private

        def settings_json
          { retention_years: Setting.retention_years }
        end

        def parse_years(value)
          years = Integer(value.to_s, 10)
          Setting::RETENTION_YEARS_RANGE.cover?(years) ? years : nil
        rescue ArgumentError
          nil
        end
      end
    end
  end
end
