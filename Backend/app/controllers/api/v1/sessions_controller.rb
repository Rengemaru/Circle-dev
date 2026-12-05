# ログアウト（DELETE /api/v1/session）。停止中の人もできる。
module Api
  module V1
    class SessionsController < ApplicationController
      allow_suspended_user only: :destroy

      def destroy
        end_session
        head :no_content
      end
    end
  end
end
