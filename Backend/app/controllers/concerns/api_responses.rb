# 返事の形をそろえる部品（Notion「API 設計」§1）。
#
# - ない／ほかのサークルのもの → 404（あることを知らせない）
# - 止まっているサークルへの書き込み → 403（code は circle_suspended）
# - 入力が正しくない → 422。details に項目ごとの理由を入れる
# - 一覧は page と per で区切り、総件数（total）を付ける
# - 人を返すときは user_summary を使う（学生番号と氏名だけ。電話番号は返さない。API 設計 §4）
module ApiResponses
  extend ActiveSupport::Concern

  DEFAULT_PER = 50
  MAX_PER = 200

  class NotFound < StandardError; end

  class Forbidden < StandardError; end

  # 止まっているサークルへの書き込み（CircleAuthorization#require_active!）
  class CircleSuspended < StandardError; end

  included do
    rescue_from NotFound, ActiveRecord::RecordNotFound do
      render_error :not_found, "not_found", "見つかりません"
    end
    rescue_from Forbidden do
      render_error :forbidden, "forbidden", "この操作の権限がありません"
    end
    rescue_from CircleSuspended do
      render_error :forbidden, "circle_suspended", "このサークルは止まっているため、読むことしかできません"
    end
  end

  private

  # モデルの入力の決まりに合わなかったとき。
  def render_validation_failed(record)
    details = record.errors.map { |error| { field: error.attribute.to_s, code: error.type.to_s, message: error.full_message } }
    render_invalid details
  end

  # details は [{ field:, code:, message: }, ...]
  def render_invalid(details)
    render_error :unprocessable_entity, "validation_failed", "入力を確かめてください", details: details
  end

  def invalid_detail(field, code, message)
    { field: field.to_s, code: code.to_s, message: message }
  end

  # 一覧を page と per で区切る。返すのは [区切った一覧, { page:, per:, total: }]。
  def paginate(scope)
    page = [ params[:page].to_i, 1 ].max
    per = params[:per].to_i
    per = DEFAULT_PER if per <= 0
    per = [ per, MAX_PER ].min
    [ scope.offset((page - 1) * per).limit(per), { page: page, per: per, total: scope.count } ]
  end

  # 人を返すときの形。電話番号とメールアドレスは入れない。
  def user_summary(user)
    return nil if user.nil?

    { id: user.id, student_id: user.student_id, name: user.name }
  end
end
