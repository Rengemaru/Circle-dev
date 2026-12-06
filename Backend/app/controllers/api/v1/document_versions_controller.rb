# 書類の版（保存と確定のたびに1つ増える。書き換えない・消さない）。
#   GET  /api/v1/documents/:id/versions          … 版の一覧（新しい順）。部員
#   GET  /api/v1/documents/:id/versions/:number  … その版の内容。部員
#   POST /api/v1/documents/:id/versions          … 保存（kind: save）か確定（kind: confirm）。部員
#   GET  /api/v1/documents/:id/versions/:number/diff?from=n … 版 n から見た、その版の違い。部員
#   POST /api/v1/documents/:id/versions/:number/revert      … その版に戻す（新しい版が1つ増える）。管理者
#
# POST で送るもの：
#   kind          save か confirm
#   base_version  自分が見ていた版の番号（まだ版がなければ 0）。その間にほかの人が保存していたら 409（version_conflict）
#                 自分の控えがあり、その控えを書き始めた版が最後の版と違うときも 409（version_conflict。details の code は outdated）。
#                 古い版から書いた控えで、後の版を黙って上書きしない。控えを消す（DELETE /documents/:id/autosave）か、
#                 最後の版から書き直した内容で控えを置き直してから保存する。
#   message       一言メモ（空でもよい）
#   content       記入内容（項目名 → 値）。送らなければ、今の内容（自分の控え → 最後の版）をそのまま使う
#
# 確かめる順：止まっているサークル（403）→ 確定ずみ・ほかの人の控え・版のぶつかり（409）→ 入力の決まりと枠（422）。
# 入力もれ（必須が空）は、保存はできるが確定はできない（開発者の決定・2026-12-05）。
# 自動で入る項目と計算は、保存・確定のたびにその時点の値で入れ直す（開発者の決定・2026-12-05）。
module Api
  module V1
    class DocumentVersionsController < ApplicationController
      include DocumentAccess

      KINDS = %w[save confirm].freeze

      before_action :load_document!

      def index
        versions, meta = paginate(@document.versions.reorder(number: :desc))
        render json: { versions: versions.map { |version| version_json(version) }, **meta }
      end

      # その版を作ったときの定義ファイルの版（template_set）で読む。
      def show
        version = find_version!(params[:number])
        render json: { version: version_json(version).merge(content: version_content(version).last) }
      end

      # 違いは保存せず、その場で作る（Documents::Diff）。書類の内容を全部並べ、行ごとに「そのまま／増えた／消えた」を付ける。
      # from を付けなければ、1つ前の版と比べる。from=0（か、版1で from なし）は「何もない所から」で、全部が「増えた」になる。
      def diff
        version = find_version!(params[:number])
        from = params[:from].presence || (version.number - 1).to_s
        return render_invalid([ invalid_detail(:from, :invalid, "from に、比べる元の版の番号を送ってください") ]) unless from.match?(/\A\d+\z/)

        base = from.to_i.zero? ? nil : find_version!(from)
        comparison = Documents::Diff.new(*(base ? version_content(base) : [ nil, nil ]), *version_content(version))
        render json: { diff: { from: base && version_json(base), to: version_json(version),
                               changed: comparison.changed_count, sections: comparison.sections } }
      end

      # その版の内容をそのまま写した保存の版が、1つ増える。履歴は消えない。
      # 確定ずみの書類は、先に確定を取り消してから戻す（409。開発者の決定・2026-12-06）。
      # ほかの人の控えがある間は戻せない（409）。自分の控えは消える。
      # 写すのは内容だけで、定義ファイルの版はその版のまま。古い版の定義ファイルの内容なら、次に開いたときに新しい版へ切り替わる。
      def revert
        raise ApiResponses::Forbidden unless document_admin?

        require_active!(@document.circle)
        source = find_version!(params[:number])
        result = Document.transaction do
          @document.lock!
          @document.versions.reset
          latest = @document.latest_version
          next :confirmed if @document.confirmed?
          next :autosave_conflict if autosave_by_other?

          version = Documents::Snapshot.copy!(@document, source, number: latest.number + 1, kind: :save,
                                                                 message: params[:message].presence || "版#{source.number}に戻しました",
                                                                 author: current_user, author_name: current_user.name)
          @document.update!(autosave: nil, autosave_author: nil, autosave_at: nil, autosave_base_version: nil, updated_at: Time.current)
          record_audit("revert_document", circle: @document.circle, target: @document,
                                          detail: { kind: @document.kind, from_version: latest.number, to_version: source.number, version: version.number })
          :ok
        end
        return render_conflict(result) unless result == :ok

        @document.versions.reset
        resolve_kind!
        render json: { document: document_detail }
      end

      def create
        require_active!(@document.circle)
        errors = request_errors
        return render_invalid(errors) if errors.any?

        confirm = params[:kind] == "confirm"
        result = Document.transaction do
          @document.lock!
          @document.versions.reset
          latest = @document.latest_version
          next :confirmed if @document.confirmed?
          next :autosave_conflict if autosave_by_other?
          next :version_conflict if params[:base_version].to_i != latest&.number.to_i
          next :autosave_outdated if autosave_outdated?

          previous = current_content.first
          data = params[:content].nil? ? previous : content_builder.build(params[:content], previous: previous)
          validator = Documents::Validator.new(@kind, data, member_student_ids: content_builder.member_student_ids)
          details = validator.errors
          details += validator.missing_errors if confirm
          next details if details.any?

          annotations = confirm ? Documents::ConfirmActions.apply!(@kind, @document, data) : {}
          version = Documents::Snapshot.write!(@document, @kind, data,
                                               { number: latest&.number.to_i + 1, kind: params[:kind], message: params[:message].presence,
                                                 author: current_user, author_name: current_user.name },
                                               annotations: annotations)
          @document.update!(autosave: nil, autosave_author: nil, autosave_at: nil, autosave_base_version: nil, confirmed_at: confirm ? Time.current : nil)
          record_confirm(version, annotations) if confirm
          :ok
        end
        return render_conflict(result) if result.is_a?(Symbol) && result != :ok
        return render_invalid(result) if result.is_a?(Array)

        @document.versions.reset
        resolve_kind!
        render json: { document: document_detail }, status: :created
      end

      private

      # その版を作ったときの定義ファイルの版で読む → [ 種類, 内容 ]
      def version_content(version)
        kind = DocumentKind.find(@document.kind, version.template_set) || raise(ApiResponses::NotFound)
        [ kind, Documents::Snapshot.read(kind, version) ]
      end

      def request_errors
        errors = []
        errors << invalid_detail(:kind, :inclusion, "kind は save か confirm にしてください") unless KINDS.include?(params[:kind].to_s)
        unless params[:base_version].to_s.match?(/\A\d+\z/)
          errors << invalid_detail(:base_version, :invalid, "base_version に、見ていた版の番号を送ってください（まだ版がなければ 0）")
        end
        unless params[:content].nil? || params[:content].is_a?(ActionController::Parameters)
          errors << invalid_detail(:content, :invalid, "content は項目名と値の組にしてください")
        end
        errors
      end

      def render_conflict(result)
        case result
        when :confirmed then render_error(:conflict, "document_confirmed", "確定ずみの書類は、確定を取り消すまで直せません")
        when :autosave_conflict then render_error(:conflict, "autosave_conflict", "#{@document.autosave_author&.name || 'ほかの人'}が編集中です")
        when :autosave_outdated
          render_error(:conflict, "version_conflict",
                       "この控えは版#{@document.autosave_base_version}から書き始めたものです。その後にほかの人が保存しました",
                       details: [ { field: "autosave", code: "outdated", message: "控えの元の版が古くなっています",
                                    base_version: @document.autosave_base_version, latest_version: @document.latest_version&.number.to_i } ])
        else render_error(:conflict, "version_conflict", "ほかの人が先に保存しました")
        end
      end

      def record_confirm(version, annotations)
        withdrawn = annotations.select { |_user_id, extra| extra["_withdrew"] }.keys
        record_audit("confirm_document", circle: @document.circle, target: @document,
                                         detail: { kind: @document.kind, version: version.number, template_set: version.template_set,
                                                   withdrawn_user_ids: withdrawn }.reject { |_name, value| value == [] })
      end
    end
  end
end
