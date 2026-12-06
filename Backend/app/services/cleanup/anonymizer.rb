module Cleanup
  # 卒業後に「残さない」を選んだ人の氏名と学生番号を「匿名」にする（要件メモ §5-2、§2「UX レビューで決めたこと」）。
  # Graduation が、users の行を消す直前に、同じトランザクションの中で呼ぶ。
  #
  #   版の中の人（version_people）      … 行は消さない（人数が変わらないように）。氏名・学生番号・extra（電話など）を消し、anonymized を立てる
  #   版の作成者（document_versions）   … author_name を「匿名」にする
  #   操作の記録（audit_logs）           … 「誰が」（actor_name）と、「対象」（detail の中のその人の氏名・学生番号）を「匿名」にする
  #   自動保存の控え（documents.autosave）… その人の行と、責任者・代表者などの欄だけ匿名にする（ほかの人の書きかけは残す。開発者の決定・TASK_24）
  #
  # 版と操作の記録は書き換えない決まり（AppendOnly）の例外として、この処理だけが update_all で書き換える。
  class Anonymizer
    ANONYMOUS = Documents::Snapshot::ANONYMOUS
    # 控えの中で、その人の行から消す項目（氏名は「匿名」にする）
    ROW_CLEARED = %w[user_id student_id phone position faculty department].freeze
    # 控えの中の「1人」の欄（responsible_student_id など）で消す部分
    PERSON_CLEARED = %w[student_id phone faculty department].freeze

    def initialize(user)
      @user = user
      @user_id = user.id
      @student_id = user.student_id
    end

    def call
      anonymize_version_people
      DocumentVersion.where(author_id: @user_id).update_all(author_name: ANONYMOUS)
      anonymize_audit_logs
      anonymize_autosaves
    end

    private

    def anonymize_version_people
      rows = VersionPerson.where(user_id: @user_id)
      # アカウントにひもづかずに写された行（そのとき部員でなかったなど）も、学生番号が同じなら同じ人
      rows = rows.or(VersionPerson.where(user_id: nil, student_id: @student_id)) if @student_id
      rows.update_all(student_id: nil, name: nil, extra: {}, anonymized: true, updated_at: Time.current)
    end

    def anonymize_audit_logs
      AuditLog.where(actor_id: @user_id).update_all(actor_name: ANONYMOUS)

      mentioning(AuditLog, "detail").or(AuditLog.where(target_type: "User", target_id: @user_id)).find_each do |log|
        detail = scrub_detail(log.detail, top: log.target_type == "User" && log.target_id == @user_id)
        AuditLog.where(id: log.id).update_all(detail: detail) if detail != log.detail
      end
    end

    def anonymize_autosaves
      mentioning(Document, "autosave").find_each do |document|
        autosave = scrub_autosave(document.autosave)
        document.update_columns(autosave: autosave) if autosave != document.autosave
      end
    end

    # jsonb の列の中に、その人の id か学生番号が出てくる行
    def mentioning(model, column)
      words = [ @user_id, @student_id ].compact.map { |word| "%#{model.sanitize_sql_like(word)}%" }
      words.map { |word| model.where("#{column}::text LIKE ?", word) }.reduce(:or)
    end

    def match?(hash)
      hash["user_id"] == @user_id || (@student_id && hash["student_id"] == @student_id)
    end

    # 操作の記録の detail。その人を指す塊（user_id か student_id が同じ）の user_name・name・student_id を「匿名」にする。
    # top は、記録の対象（target）がその人のとき（電話番号を見た、停止など）。detail の一番外がその人の塊になる。
    def scrub_detail(value, top: false)
      case value
      when Hash
        scrubbed = value.transform_values { |child| scrub_detail(child) }
        if top || match?(value)
          %w[user_name name student_id].each { |key| scrubbed[key] = ANONYMOUS if scrubbed[key].present? }
        end
        scrubbed
      when Array then value.map { |child| scrub_detail(child) }
      else value
      end
    end

    # 自動保存の控え（記入内容の形のまま）。並びの行と「1人」の欄を見る。
    def scrub_autosave(value)
      case value
      when Hash
        scrubbed = value.transform_values { |child| scrub_autosave(child) }
        if match?(value)
          ROW_CLEARED.each { |key| scrubbed[key] = nil if scrubbed.key?(key) }
          scrubbed["name"] = ANONYMOUS if scrubbed.key?("name")
        end
        scrub_person_fields(scrubbed)
      when Array then value.map { |child| scrub_autosave(child) }
      else value
      end
    end

    def scrub_person_fields(hash)
      return hash if @student_id.nil?

      hash.each_key.select { |key| key.end_with?("_student_id") && hash[key] == @student_id }.each do |key|
        prefix = key.delete_suffix("_student_id")
        PERSON_CLEARED.each { |part| hash["#{prefix}_#{part}"] = nil if hash.key?("#{prefix}_#{part}") }
        hash["#{prefix}_name"] = ANONYMOUS if hash.key?("#{prefix}_name")
      end
      hash
    end
  end
end
