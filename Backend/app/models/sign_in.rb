# ログインの共通の処理。本物のログイン（Microsoft）と開発用の口の両方がここを通る。
# 開発用だけ別の道を通って、本物で初めて壊れることを防ぐため（Notion「認証の設計」2-5）。
#
# 1. テナント（大学の Microsoft の組織）の番号を確かめる
# 2. メールのドメインを確かめる
# 3. Microsoft の利用者番号（oid）で利用者を探す。いなければ作り、メールアドレスから学生番号を入れる
#
# 学生番号は初めてのときだけ入れる。後から変わらない（User で attr_readonly）。
class SignIn
  class Denied < StandardError
    attr_reader :code

    def initialize(code)
      @code = code
      super(code.to_s)
    end
  end

  def initialize(config)
    @config = config
  end

  # oid：Microsoft の利用者番号、tid：組織の番号、email：サインイン名、name：表示名（今は使わない）
  def call(oid:, tid:, email:, name: nil)
    raise Denied.new(:invalid_identity) if oid.blank?
    raise Denied.new(:tenant_not_allowed) unless tid.present? && tid == @config.tenant_id
    raise Denied.new(:domain_not_allowed) unless @config.email_allowed?(email)

    email = email.downcase
    user = User.find_by(entra_oid: oid)
    if user
      user.update!(email: email) if user.email != email
      return user
    end

    create_user(oid, email)
  end

  private

  def create_user(oid, email)
    student_id = @config.student_id_from(email)
    raise Denied.new(:student_id_taken) if student_id && User.exists?(student_id: student_id)

    User.create!(entra_oid: oid, email: email, student_id: student_id)
  rescue ActiveRecord::RecordNotUnique
    # 同じ人が同時に2回ログインしたとき
    User.find_by!(entra_oid: oid)
  end
end
