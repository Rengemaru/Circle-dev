module Documents
  # 確定したときの動き（定義ファイルの on_confirm。一覧は FormPackages::Catalog::ACTIONS）と、
  # 確定を取り消したときに元へ戻す処理。
  #
  #   mark_entry_form      … 載せた人の入部届の印を「届に載せた」にする
  #   mark_withdrawal_form … 載せた人の退部届の印を「届に載せた」にし、在籍中の人は退部にする
  #   sync_event           … 行事の一覧用の写し（行事名・日時）を更新する
  #
  # 何を変えたかは、版の中の人の extra に控える（_membership_id、_withdrew）。取り消しはその控えだけを見て戻す：
  #   - 印が「届に載せた」のままの人だけ「まだ」に戻す（その後で「提出ずみ」にした人は触らない）
  #   - その確定で退部になった人は、在籍に戻す（開発者の決定・2026-12-05）。役員だった人の役は戻らない。
  #     先に「退部にする」で退部にしてあった人は退部のままで、印だけ「まだ」に戻る
  #   - sync_event は戻すものがない（写しは次の確定でまた更新される）
  module ConfirmActions
    module_function

    # 戻り値：{ user_id => extra に足す控え }
    def apply!(kind, document, data)
      annotations = {}
      user_ids = listed_user_ids(kind, data)
      kind.actions.each do |action|
        case action
        when "mark_entry_form" then user_ids.each { |user_id| merge!(annotations, user_id, mark_entry(document.circle, user_id)) }
        when "mark_withdrawal_form" then user_ids.each { |user_id| merge!(annotations, user_id, mark_withdrawal(document.circle, user_id)) }
        when "sync_event" then sync_event(document, data)
        end
      end
      annotations
    end

    # 戻り値：操作の記録に書く中身
    def revert!(kind, version)
      summary = { unmarked_membership_ids: [], rejoined_membership_ids: [] }
      return summary if (kind.actions & %w[mark_entry_form mark_withdrawal_form]).empty?

      version.people.each do |person|
        membership = Membership.find_by(id: person.extra["_membership_id"])
        next if membership.nil?

        revert_entry(membership, summary) if kind.actions.include?("mark_entry_form")
        revert_withdrawal(membership, person.extra["_withdrew"], summary) if kind.actions.include?("mark_withdrawal_form")
      end
      summary
    end

    def listed_user_ids(kind, data)
      kind.definition.fields.select { |field| field["type"] == "member_list" }
          .flat_map { |field| Array(data[field["key"]]) }.filter_map { |row| row["user_id"] if row.is_a?(Hash) }.uniq
    end

    def merge!(annotations, user_id, extra)
      annotations[user_id] = annotations.fetch(user_id, {}).merge(extra) if extra
    end

    def mark_entry(circle, user_id)
      membership = circle.memberships.active.find_by(user_id: user_id)
      return nil unless membership&.entry_form_not_yet?

      membership.update!(entry_form: :listed)
      { "_membership_id" => membership.id }
    end

    def mark_withdrawal(circle, user_id)
      membership = circle.memberships.active.find_by(user_id: user_id)
      if membership
        membership.officers.destroy_all
        membership.update!(withdrawn_at: Time.current, withdrawal_form: :listed)
        return { "_membership_id" => membership.id, "_withdrew" => true }
      end

      membership = circle.memberships.where.not(withdrawn_at: nil).where(user_id: user_id, withdrawal_form: :not_yet).order(withdrawn_at: :desc).first
      return nil if membership.nil?

      membership.update!(withdrawal_form: :listed)
      { "_membership_id" => membership.id }
    end

    def sync_event(document, data)
      document.event&.update!(name: data["event_name"].presence, start_at: Calculations.time(data["start_at"]), end_at: Calculations.time(data["end_at"]))
    end

    def revert_entry(membership, summary)
      return unless membership.entry_form_listed?

      membership.update!(entry_form: :not_yet)
      summary[:unmarked_membership_ids] << membership.id
    end

    def revert_withdrawal(membership, withdrew, summary)
      return unless membership.withdrawal_form_listed?

      # 入り直していたら（在籍中の行が別にあれば）、在籍には戻さず印だけ戻す
      if withdrew && !Membership.active.exists?(circle_id: membership.circle_id, user_id: membership.user_id)
        membership.update!(withdrawn_at: nil, withdrawal_form: :not_applicable)
        summary[:rejoined_membership_ids] << membership.id
      else
        membership.update!(withdrawal_form: :not_yet)
        summary[:unmarked_membership_ids] << membership.id
      end
    end
  end
end
