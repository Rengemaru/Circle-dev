# 全体の管理者のホーム（GET /api/v1/admin/home）。全体の管理者だけ。
#
# 「やること」に出すのは、管理者（部長・副部長）がいないサークルだけ（開発者の決定・2026-12-06）。
# 止まっているサークルも含める（再開の前に管理者を決められるため）。押すと管理者の指定へ進む想定。
# 形はサークルのホーム（GET /circles/:circle_id/home）の todos と同じ（type と中身）。やることがなければ空の並び。
module Api
  module V1
    module Admin
      class HomesController < BaseController
        def show
          circles = Circle.where.not(id: Officer.admins.select(:circle_id)).order(:name, :id).to_a
          todos = []
          if circles.any?
            todos << { type: "circles_without_admin", count: circles.size,
                       circles: circles.map { |circle| { id: circle.id, name: circle.name, status: circle.status } } }
          end
          render json: { todos: todos }
        end
      end
    end
  end
end
