# 自分（GET /api/v1/me）と初回登録（POST /api/v1/me）。
# 停止中の人も自分の情報は見られる（停止されたことが画面で分かるように）。登録はできない。
module Api
  module V1
    class MeController < ApplicationController
      allow_suspended_user only: :show

      def show
        render json: MePresenter.new(current_user).as_json
      end

      # 学生番号は受け取らない（ログインのときにメールアドレスから入れずみ。送っても無視する）。
      # 学生番号のない人（教職員など）は氏名だけ。
      def create
        user = current_user
        return render_error(:conflict, "already_registered", "すでに登録ずみです") if user.registered?

        user.assign_attributes(registration_params(user))
        if user.save(context: :registration)
          render json: MePresenter.new(user).as_json
        else
          details = user.errors.map { |error| { field: error.attribute.to_s, code: error.type.to_s, message: error.full_message } }
          render_error :unprocessable_entity, "validation_failed", "入力を確かめてください", details: details
        end
      end

      private

      def registration_params(user)
        fields = user.student_id ? %i[name phone graduation_year keep_after_graduation] : %i[name]
        params.permit(*fields)
      end
    end
  end
end
