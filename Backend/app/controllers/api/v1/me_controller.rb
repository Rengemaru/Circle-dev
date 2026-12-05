# 自分（GET /api/v1/me）、初回登録（POST /api/v1/me）、プロフィールを直す（PATCH /api/v1/me）。
# 停止中の人も自分の情報は見られる（停止されたことが画面で分かるように）。登録と直すことはできない。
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
        save_profile(user)
      end

      # 直せるのは初回登録と同じ項目。学生番号は変えられない（送っても無視する）。
      # 入力の決まりも初回登録と同じ（氏名を空にできない、学生は「卒業後に残すか」を空にできない）。
      def update
        user = current_user
        return render_error(:conflict, "not_registered", "先に初回登録をしてください") unless user.registered?

        user.assign_attributes(registration_params(user))
        save_profile(user)
      end

      private

      def save_profile(user)
        if user.save(context: :registration)
          render json: MePresenter.new(user).as_json
        else
          render_validation_failed user
        end
      end

      def registration_params(user)
        fields = user.student_id ? %i[name phone graduation_year keep_after_graduation] : %i[name]
        params.permit(*fields)
      end
    end
  end
end
