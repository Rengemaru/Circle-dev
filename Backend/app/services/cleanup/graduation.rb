module Cleanup
  # 卒業した人を消す。
  #
  # 対象：卒業予定の年度が終わって1か月たった人（年度 2026 → 2027-03-31 に終わる → 2027-05-01 0:00（日本時間）から）。
  # 対象にならない人：
  #   - 学生番号のない人（教職員、全体の管理者の共用アドレスなど）
  #   - 全体の管理者（SUPER_ADMIN_EMAILS のアドレス。学生番号があっても消さない）
  #   - 卒業予定の年度が空の人
  #
  # 消し方（1人ごとに1つのトランザクション）：
  #   1. 「残さない」人（keep_after_graduation が true でない人。空も「残さない」に数える）は、先に Anonymizer で匿名にする
  #   2. users の行を消す。あとは DB の外部キーが行う：
  #        所属・役員・入部申請・ブロック（された側）     … 一緒に消える（ON DELETE CASCADE）
  #        書類と行事の作成者・控えの持ち主・受理した人・ブロックした人・版の作成者・版の中の人・操作の記録の「誰が」
  #                                                        … ひもだけ空になる（ON DELETE SET NULL）
  #      「残す」人の名前は、版の作成者（author_name）・版の中の人・操作の記録（actor_name、detail）の写しに残る。
  #   3. 部長・副部長が1人もいなくなったサークルは、結果の記録に書く（全体の管理者のホームの「やること」にも出る）
  class Graduation
    Target = Data.define(:id, :student_id, :name, :graduation_year, :keep, :deadline, :circles)
    Result = Data.define(:dry_run, :as_of, :targets, :deleted, :circles_without_admin, :failures)

    # 卒業予定の年度 year の人を消してよくなる時刻（年度の終わり（翌年3月31日）の1か月後）
    def self.deadline(year)
      ZONE.local(year + 1, 5, 1)
    end

    def initialize(dry_run:, now: Time.current)
      @dry_run = dry_run
      @now = now.in_time_zone(ZONE)
    end

    def call
      targets = find_targets
      return Result.new(dry_run: true, as_of: @now, targets: targets, deleted: [], circles_without_admin: [], failures: []) if @dry_run
      return Result.new(dry_run: false, as_of: @now, targets: [], deleted: [], circles_without_admin: [], failures: []) if targets.empty?

      Cleanup.record!("purge_graduates_start", plan_detail(targets), at: @now)
      deleted = []
      lost_circle_ids = []
      failures = []
      targets.each do |target|
        outcome = purge!(target.id)
        next if outcome.nil?

        deleted << target
        lost_circle_ids.concat(outcome)
      rescue StandardError => e
        failures << Failure.new(id: target.id, error: e.class.name)
        Rails.logger.error("[cleanup] 卒業した人を消せませんでした user_id=#{target.id} #{e.class}: #{e.message}")
      end
      lost = lost_circle_ids.uniq.select { |circle_id| !Officer.admins.exists?(circle_id: circle_id) }
      Cleanup.record!("purge_graduates_finish", finish_detail(targets, deleted, lost, failures), at: [ Time.current, @now ].max)
      Result.new(dry_run: false, as_of: @now, targets: targets, deleted: deleted, circles_without_admin: lost, failures: failures)
    end

    # いま消してよい人。全体の管理者は SQL で絞れない（設定と比べる）ので、読んでから外す。
    def find_targets
      User.where.not(student_id: nil).where(graduation_year: ..latest_year).order(:graduation_year, :student_id)
          .includes(memberships: :circle).reject(&:super_admin?).map { |user| target_for(user) }
    end

    private

    # 卒業予定の年度がこれ以下の人は、もう期限を過ぎている
    def latest_year
      @now >= ZONE.local(@now.year, 5, 1) ? @now.year - 1 : @now.year - 2
    end

    def eligible?(user)
      user.student_id.present? && user.graduation_year.present? && !user.super_admin? &&
        @now >= self.class.deadline(user.graduation_year)
    end

    def keep?(user) = user.keep_after_graduation == true

    def target_for(user)
      circles = user.memberships.select(&:active?).map { |membership| membership.circle.name }
      Target.new(id: user.id, student_id: user.student_id, name: user.name, graduation_year: user.graduation_year,
                 keep: keep?(user), deadline: self.class.deadline(user.graduation_year), circles: circles)
    end

    # 1人を消す。消したら、その人が部長・副部長だったサークルの id を返す。もう対象でなければ nil（何もしない）。
    def purge!(user_id)
      ActiveRecord::Base.transaction do
        user = User.lock.find_by(id: user_id)
        next nil if user.nil? || !eligible?(user)

        admin_circle_ids = Officer.admins.joins(:membership).where(memberships: { user_id: user.id }).pluck(:circle_id)
        Anonymizer.new(user).call unless keep?(user)
        User.where(id: user.id).delete_all # 所属などは DB の外部キーが消す・空にする（上の説明）
        admin_circle_ids
      end
    end

    # 操作の記録には氏名・学生番号を書かない（「残さない」人の分が記録に残らないように）
    def plan_detail(targets)
      { as_of: @now.iso8601, users: targets.size, keep: targets.count(&:keep), anonymize: targets.count { |target| !target.keep } }
    end

    def finish_detail(targets, deleted, lost, failures)
      { as_of: @now.iso8601, planned: targets.size, deleted: deleted.size, anonymized: deleted.count { |target| !target.keep },
        failed: failures.size, circles_without_admin: lost }
    end
  end
end
