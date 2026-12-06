# 書類。
#   GET    /api/v1/circles/:circle_id/documents … 書類の一覧（q、kind、status、author_id で絞る）。部員
#   POST   /api/v1/circles/:circle_id/documents … 新しく作る（kind と、報告書なら event_id）。自動で入る内容を埋めて返す。部員（種類による）
#   GET    /api/v1/documents/:id                … 今の内容、自動保存の控え、入力もれ、自分にできる操作。部員
#   PUT    /api/v1/documents/:id/autosave       … 自動保存の控えを置く（履歴には載らない）。部員
#   DELETE /api/v1/documents/:id/autosave       … 自分の自動保存の控えを消す。部員
#   POST   /api/v1/documents/:id/unconfirm      … 確定を取り消す。管理者
#   DELETE /api/v1/documents/:id                … 書類を消す。管理者
#   POST   /api/v1/documents/:id/duplicate      … 複製する（行事の申請だけ）。部員
#   GET    /api/v1/documents/:id/pdf?version=n  … PDF を出す（確定した版だけ。保存せず、その場で作る）。部員
#
# 保存と確定（版を足す）は DocumentVersionsController。
# 管理者だけが作れる種類の書類は、一般の部員には一覧に出さず、開こうとしても 404。
# 止まっているサークルでは、読む口と PDF だけ通す（書き込みは 403・circle_suspended）。
module Api
  module V1
    class DocumentsController < ApplicationController
      include DocumentAccess

      STATUSES = %w[draft confirmed].freeze

      before_action :load_document!, only: %i[show destroy autosave discard_autosave unconfirm pdf duplicate]

      # 更新が新しい順。status は draft（確定していない）か confirmed（確定ずみ）。
      # q は、書類の題（行事名）と種類の名前の一部。
      def index
        circle = circle_for_member!(params[:circle_id])
        kinds = DocumentKind.all.select { |kind| kind.visible_to?(role_in(circle)) }.index_by(&:id)
        status = params[:status].presence
        return render_invalid([ invalid_detail(:status, :inclusion, "status は draft か confirmed にしてください") ]) if status && STATUSES.exclude?(status)

        scope = circle.documents.where(kind: kinds.keys)
        scope = scope.where(kind: params[:kind].to_s) if params[:kind].present?
        scope = status == "confirmed" ? scope.where.not(confirmed_at: nil) : scope.where(confirmed_at: nil) if status
        scope = scope.where(created_by_id: params[:author_id].to_s) if params[:author_id].present?
        scope = search(scope, kinds, params[:q].to_s.strip)
        documents, meta = paginate(scope.order(updated_at: :desc, id: :asc))
        documents = documents.includes(:created_by, :event).to_a
        titles = titles_for(documents)
        render json: { documents: documents.map { |document| document_summary(document, kinds[document.kind], titles[document.id]) }, **meta }
      end

      # 作った時点では版がない（最初の「保存」で版1ができる）。行事の申請は、行事も1つ作る。
      # 報告書（event: confirmed の種類）は、申請が確定している行事からだけ作れる。event_id を受け取り、
      # 申請のときの内容（定義ファイルの default: event.◯◯）を初期値に入れる。
      # その行事の報告書が既にあれば、新しく作らずにそれを返す（200。続きから書ける）。
      def create
        circle = require_active!(circle_for_member!(params[:circle_id]))
        @role = role_in(circle)
        @kind = DocumentKind.find(params[:kind])
        return render_invalid([ invalid_detail(:kind, :inclusion, "その書類の種類はありません") ]) if @kind.nil?
        raise ApiResponses::Forbidden unless @kind.visible_to?(@role)

        from_event = @kind.event_link == "confirmed"
        event = circle.events.find_by(id: params[:event_id].to_s) if from_event
        return render_invalid([ invalid_detail(:event_id, :blank, "報告する行事を選んでください") ]) if from_event && params[:event_id].blank?
        return render_invalid([ invalid_detail(:event_id, :inclusion, "その行事はありません") ]) if from_event && event.nil?

        status = :created
        @document = Document.transaction do
          if event
            event.lock! # 同じ行事の報告書が、同時に2つできないようにする
            existing = event.documents.reload && event.report
          end
          if existing
            status = :ok
            next existing
          end
          next nil if from_event && !event.application&.confirmed?

          event = circle.events.create!(created_by: current_user) if @kind.event_link == "new"
          circle.documents.create!(kind: @kind.id, created_by: current_user, event: event)
        end
        return render_invalid([ invalid_detail(:event_id, :not_confirmed, "申請が確定している行事を選んでください") ]) if @document.nil?

        resolve_kind!
        render json: { document: document_detail }, status: status
      end

      def show
        render json: { document: document_detail }
      end

      # 控えは書類ごとに1つ。ほかの人の控えがあるときは 409。takeover: true を付けると、控えの持ち主が自分に変わる
      # （content を送らなければ、控えの中身と元の版はそのまま引き継ぐ）。確定ずみの書類は、取り消すまで自動保存できない（409）。
      # content を送るときは base_version（その内容をどの版から書き始めたか。まだ版がなければ 0）も送る。
      # 控えの元の版が最後の版と違うと、その控えでは保存・確定できない（409。古い版の内容で後の版を上書きしない）。
      def autosave
        require_active!(@document.circle)
        content = params[:content]
        errors = autosave_errors(content)
        return render_invalid(errors) if errors.any?

        takeover = ActiveModel::Type::Boolean.new.cast(params[:takeover])
        result = Document.transaction do
          @document.lock!
          @document.versions.reset
          next :confirmed if @document.confirmed?
          next :conflict if autosave_by_other? && !takeover

          latest = @document.latest_version&.number.to_i
          base = content.nil? ? @document.autosave_base_version : params[:base_version].to_i
          next :base_too_new if base.to_i > latest

          content = content.nil? ? (@document.autosave || {}) : content_builder.build(content, previous: current_content.first)
          @document.update!(autosave: content, autosave_author: current_user, autosave_at: Time.current, autosave_base_version: base || latest)
          :ok
        end
        return render_confirmed if result == :confirmed
        return render_autosave_conflict if result == :conflict
        return render_invalid([ invalid_detail(:base_version, :invalid, "base_version が、最後の版より新しくなっています") ]) if result == :base_too_new

        render json: { autosave: autosave_json, content: @document.autosave }
      end

      # 自分の自動保存の控えを消す（「最新の版を読み込む」など）。ほかの人の控えは消せない（409。引き継いでから消す）。
      # 控えがなければ何もしない。返事は控えを消した後の書類（最後の版の内容）。
      def discard_autosave
        require_active!(@document.circle)
        result = Document.transaction do
          @document.lock!
          next :conflict if autosave_by_other?

          @document.update!(autosave: nil, autosave_author: nil, autosave_at: nil, autosave_base_version: nil) if @document.autosave.present?
          :ok
        end
        return render_autosave_conflict if result == :conflict

        render json: { document: document_detail }
      end

      # 同じ内容で保存の版が1つ増え、確定したときの動き（届の印など）を元に戻す。
      def unconfirm
        raise ApiResponses::Forbidden unless document_admin?

        require_active!(@document.circle)
        result = Document.transaction do
          @document.lock!
          confirmed = @document.latest_version
          next :not_confirmed unless @document.confirmed? && confirmed

          reverted = Documents::ConfirmActions.revert!(@kind, confirmed)
          version = Documents::Snapshot.copy!(@document, confirmed, number: confirmed.number + 1, kind: :save,
                                                                    message: params[:message].presence || "確定を取り消しました",
                                                                    author: current_user, author_name: current_user.name)
          @document.update!(confirmed_at: nil)
          record_audit("unconfirm_document", circle: @document.circle, target: @document,
                                             detail: { kind: @document.kind, confirmed_version: confirmed.number, version: version.number, **reverted })
          :ok
        end
        return render_error(:conflict, "not_confirmed", "この書類は確定していません") unless result == :ok

        @document.versions.reset
        resolve_kind!
        render json: { document: document_detail }
      end

      # 元の書類の最後の版の内容を写した、新しい下書きを作る（版1が「保存」でできる）。行事も新しく1つできる。
      # 複製できるのは行事の申請だけ（開発者の決定・2026-12-06）。ほかの種類は 422（not_duplicable）。
      # 定義ファイルは一番新しい版を使う（同じ名前の項目だけ引き継ぐ）。自動で入る項目は、複製した時点の値を取り直す。
      # 参加者は、いま候補にいる人だけ残す。責任者が在籍中でなければ空にする。
      # 元の書類が確定ずみでも複製できる。自動保存の控えは写さない。まだ版のない書類は複製できない（409）。
      # 日付の欄（定義ファイルの date・datetime。開始・終了、提出日など）は空にする（開発者の決定・2026-12-06 TASK_23）。
      # 空にした欄は返事の cleared_fields（{ section, field, label } の並び）で返す。空の日付は入力もれなので、入れるまで確定できない。
      def duplicate
        circle = require_active!(@document.circle)
        kind = DocumentKind.find(@document.kind)
        return render_error(:unprocessable_entity, "not_duplicable", "この種類の書類は複製できません") unless kind&.duplicable?

        source = @document
        latest = source.latest_version
        return render_error(:conflict, "not_saved", "まだ保存していない書類は複製できません") if latest.nil?

        source_data = Documents::Snapshot.read(@stored_kind, latest)
        cleared = []
        @document = Document.transaction do
          event = circle.events.create!(created_by: current_user)
          copy = circle.documents.create!(kind: kind.id, created_by: current_user, event: event)
          content = Documents::Content.new(kind: kind, circle: circle, user: current_user, document: copy)
          data = content.carry_over(source_data)
          cleared = content.date_fields
          title = source_data["event_name"].presence || kind.name
          message = "「#{title}」を複製しました#{'（日付は空にしました）' if cleared.any?}"
          Documents::Snapshot.write!(copy, kind, data, { number: 1, kind: :save, message: message,
                                                         author: current_user, author_name: current_user.name })
          record_audit("duplicate_document", circle: circle, target: copy, detail: { kind: kind.id, source_document_id: source.id, title: title })
          copy
        end
        resolve_kind!
        render json: { document: document_detail, cleared_fields: cleared }, status: :created
      end

      # 確定ずみの書類は、先に確定を取り消してから消す（開発者の決定・2026-12-05）。版と、版の中の人も一緒に消える。
      # 行事の申請を消すと、その行事も消す（ほかの書類が使っていなければ）。
      def destroy
        raise ApiResponses::Forbidden unless document_admin?

        require_active!(@document.circle)
        return render_confirmed("確定ずみの書類は消せません。先に確定を取り消してください") if @document.confirmed?

        Document.transaction do
          data, = current_content
          record_audit("delete_document", circle: @document.circle, target: @document,
                                          detail: { kind: @document.kind, title: data["event_name"].presence || @kind.name,
                                                    versions: @document.versions.size })
          event = @document.event
          @document.delete # 版は書き換えられない決まりなので、DB の外部キー（ON DELETE CASCADE）に消させる
          event.destroy! if event && @kind.event_link == "new" && !event.documents.exists?
        end
        head :no_content
      end

      # version を付けなければ、一番新しい確定の版。出る様式を1つの PDF にまとめて返す。
      def pdf
        version = if params[:version].present?
          @document.versions.find { |candidate| candidate.number.to_s == params[:version].to_s } || raise(ApiResponses::NotFound)
        else
          @document.versions.reverse.find(&:kind_confirm?)
        end
        return render_error(:conflict, "not_confirmed", "PDF にできるのは、確定した版だけです") unless version&.kind_confirm?

        kind = DocumentKind.find(@document.kind, version.template_set) || raise(ApiResponses::NotFound)
        bytes = FormPdf::Builder.new(kind: kind.id, version: kind.version, data: Documents::Snapshot.read(kind, version)).render
        send_data bytes, type: "application/pdf", disposition: "attachment", filename: "#{@document.kind}_#{version.number}.pdf"
      rescue FormPdf::ContentError => e
        render_invalid e.details
      end

      private

      def autosave_errors(content)
        return [ invalid_detail(:content, :invalid, "content は項目名と値の組にしてください") ] unless content.nil? || content.is_a?(ActionController::Parameters)
        return [] if content.nil? || params[:base_version].to_s.match?(/\A\d+\z/)

        [ invalid_detail(:base_version, :invalid, "base_version に、書き始めた版の番号を送ってください（まだ版がなければ 0）") ]
      end

      def render_confirmed(message = "確定ずみの書類は、確定を取り消すまで直せません")
        render_error :conflict, "document_confirmed", message
      end

      def render_autosave_conflict
        name = @document.autosave_author&.name
        render_error :conflict, "autosave_conflict", "#{name || 'ほかの人'}が編集中です"
      end

      # 題（最後の版の行事名）か、種類の名前に q が入っている書類
      def search(scope, kinds, query)
        return scope if query.empty?

        pattern = "%#{Document.sanitize_sql_like(query)}%"
        named = kinds.values.select { |kind| kind.name.include?(query) }.map(&:id)
        latest = "SELECT dv.document_id FROM document_versions dv " \
                 "WHERE dv.number = (SELECT MAX(number) FROM document_versions WHERE document_id = dv.document_id) " \
                 "AND dv.content->>'event_name' ILIKE ?"
        scope.where("documents.kind IN (?) OR documents.id IN (#{latest})", named.presence || [ "" ], pattern)
      end

      # 書類の ID → 題（最後の版の行事名。なければ nil）
      def titles_for(documents)
        rows = DocumentVersion.where(document_id: documents.map(&:id)).order(:document_id, number: :desc)
                              .pluck(Arel.sql("DISTINCT ON (document_id) document_id"), Arel.sql("content->>'event_name'"))
        rows.to_h
      end
    end
  end
end
