# 学生番号の最初の2桁から学部・学科を引く（GET /api/v1/departments/:code）。登録画面で使う。
# 対応表（config/departments.yml）にない番号は 404。画面は学部・学科を空にして、手で書いてもらう。
module Api
  module V1
    class DepartmentsController < ApplicationController
      def show
        department = Department.find(params[:code]) || raise(ApiResponses::NotFound)
        render json: { department: department }
      end
    end
  end
end
