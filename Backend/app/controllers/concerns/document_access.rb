# 書類の API（DocumentsController・DocumentVersionsController）で共通に使う部品。
#
# 書類は「書類の番号」だけで引き、サークルはその書類から決まる（ほかのサークルの書類は 404）。
# 管理者だけが作れる種類の書類は、一般の部員には 404（API 設計 §4）。
module DocumentAccess
  extend ActiveSupport::Concern

  private

  # 見てよい書類を引く。@document・@kind・@stored_kind・@role を入れる。
  def load_document!
    @document = Document.find_by(id: params[:id]) || raise(ApiResponses::NotFound)
    @role = role_in(@document.circle)
    raise ApiResponses::NotFound if @role.nil?

    resolve_kind!
    raise ApiResponses::NotFound unless @kind&.visible_to?(@role)
  end

  # その書類が今使う定義ファイルを決める（書類のまとまりの設計 §2-6）。確定や取り消しの後にも呼び直す。
  #   @stored_kind … 最後の版を作ったときの版の定義ファイル（版がまだなければ nil）。最後の版を読むのに使う
  #   @kind        … 確定ずみなら @stored_kind（作ったときの版のまま）。
  #                  確定していなければ一番新しい版（新しい版が来ていたら、ここで切り替わる）
  # 切り替えを DB に書くのは次の保存のとき（新しい版の名前で版ができる）。開いただけでは何も書かない。
  def resolve_kind!
    latest = @document.latest_version
    @stored_kind = latest && DocumentKind.find(@document.kind, latest.template_set)
    @kind = if latest && @stored_kind.nil? then nil
    elsif @document.confirmed? && latest then @stored_kind
    else DocumentKind.find(@document.kind)
    end
  end

  # 下書きの定義ファイルが新しい版に切り替わったとき、増えた欄となくなった欄（切り替わっていなければ nil）。
  # なくなった欄の内容は、履歴の前の版に残っている。
  def template_change
    return nil if @document.confirmed? || @stored_kind.nil? || @stored_kind.version == @kind.version

    @kind.field_changes_from(@stored_kind)
  end

  def document_admin? = %i[super_admin admin].include?(@role)

  def content_builder
    Documents::Content.new(kind: @kind, circle: @document.circle, user: current_user, document: @document)
  end

  # 書類の今の内容 → [ 記入内容, どこから来たか ]
  #   確定ずみ … 確定した版そのまま（version）
  #   控えあり … 自動保存の控え（autosave）
  #   版あり   … 最後の版（version）
  #   どれもなし … 作ったばかり。自動で入る内容を埋めたもの（initial）
  # 確定していない間は、自動で入る項目と計算を、その時点の値で入れ直して返す。
  # 定義ファイルが新しい版に切り替わっていたら、同じ名前の項目だけ引き継ぐ（なくなった欄は落ちる）。
  def current_content
    latest = @document.latest_version
    return [ Documents::Snapshot.read(@kind, latest), "version" ] if @document.confirmed? && latest
    return [ content_builder.build(@document.autosave), "autosave" ] if @document.autosave.present?
    return [ content_builder.build(Documents::Snapshot.read(@stored_kind, latest)), "version" ] if latest

    [ content_builder.initial, "initial" ]
  end

  def autosave_by_other?
    @document.autosave.present? && @document.autosave_author_id.present? && @document.autosave_author_id != current_user.id
  end

  # 自分の控えが、最後の版より前の版から書き始めたものか（そのままでは保存・確定できない）
  def autosave_outdated?
    @document.autosave.present? && @document.autosave_base_version.to_i != @document.latest_version&.number.to_i
  end

  # 一覧に出す形。題は、行事名（最後の版か控え）→ 行事の名前 → 種類の名前の順に使う。
  # 行事の名前は、まだ版のない報告書（作っただけで保存していない）でも題が行事名になるように使う。
  # document.event を読むので、一覧では includes(:event) しておく。
  def document_summary(document, kind, title)
    {
      id: document.id,
      circle_id: document.circle_id,
      kind: document.kind,
      kind_name: kind&.name,
      title: title.presence || document.event&.name.presence || kind&.name,
      status: document.confirmed? ? "confirmed" : "draft",
      confirmed_at: document.confirmed_at,
      event_id: document.event_id,
      created_by: user_summary(document.created_by),
      created_at: document.created_at,
      updated_at: document.updated_at
    }
  end

  # 1件を開いたときの形（今の内容、控え、入力もれ、自分にできる操作）
  def document_detail
    data, source = current_content
    latest = @document.latest_version
    document_summary(@document, @kind, data["event_name"]).merge(
      version: latest&.number.to_i,
      template_set: @kind.version,
      template_change: template_change,
      content: data,
      content_source: source,
      autosave: autosave_json,
      missing: Documents::Validator.new(@kind, data).missing,
      permissions: permissions_json
    )
  end

  def autosave_json
    return nil if @document.autosave.blank?

    { author: user_summary(@document.autosave_author), at: @document.autosave_at, mine: @document.autosave_author_id == current_user.id,
      base_version: @document.autosave_base_version.to_i, outdated: autosave_outdated? }
  end

  # 自分にできる操作。read_only_reason は、直せないときの理由（画面の案内に使う）
  def permissions_json
    active = @document.circle.active?
    confirmed = @document.confirmed?
    reason = if !active then "circle_suspended"
    elsif confirmed then "confirmed"
    elsif autosave_by_other? then "editing_by_other"
    end
    {
      edit: active && !confirmed,
      confirm: active && !confirmed,
      unconfirm: active && confirmed && document_admin?,
      delete: active && !confirmed && document_admin?,
      revert: active && !confirmed && document_admin? && @document.versions.any?,
      duplicate: active && @kind.duplicable? && @document.versions.any?,
      pdf: @document.versions.any?(&:kind_confirm?),
      read_only_reason: reason
    }
  end

  def find_version!(number)
    @document.versions.find { |candidate| candidate.number.to_s == number.to_s } || raise(ApiResponses::NotFound)
  end

  def version_json(version)
    {
      number: version.number,
      kind: version.kind,
      message: version.message,
      template_set: version.template_set,
      author_id: version.author_id,
      author_name: version.author_name,
      created_at: version.created_at
    }
  end
end
