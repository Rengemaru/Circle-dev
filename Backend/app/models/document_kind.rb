# 書類の種類（書類のまとまり Backend/form_packages/<kind>/<version>/package.yml を読んだもの）。DB には持たない。
#
#   DocumentKind.all                          … 全部の種類の、一番新しい版
#   DocumentKind.find("event_application")    … その種類の一番新しい版（なければ nil）
#   DocumentKind.find("event_application", "v2") … 版を指定（"2" でもよい）
#
# 版のフォルダは書き換えない決まりなので、一度読んだ定義ファイルは覚えておく。
class DocumentKind
  VERSION_FORMAT = /\Av?([1-9][0-9]*)\z/

  attr_reader :id, :version, :data, :definition

  class << self
    def root = FormPdf::Builder.default_root

    def ids
      Dir.children(root).select { |name| name.match?(FormPackages::Catalog::NAME_FORMAT) && File.directory?(root.join(name)) }.sort
    end

    def all
      ids.filter_map { |id| find(id) }
    end

    def find(id, version = nil)
      id = id.to_s
      return nil unless id.match?(FormPackages::Catalog::NAME_FORMAT) && File.directory?(root.join(id))

      version = version.nil? ? latest_version(id) : normalize_version(version)
      return nil if version.nil?

      cache[[ id, version ]] ||= load(id, version)
    end

    # 行事とのつながり（new / confirmed）がその値の種類の名前
    def ids_linked(link) = all.select { |kind| kind.event_link == link }.map(&:id)

    def latest_version(id)
      numbers = Dir.children(root.join(id)).filter_map { |name| name[/\Av([1-9][0-9]*)\z/, 1]&.to_i }
      numbers.empty? ? nil : "v#{numbers.max}"
    end

    private

    def cache = (@cache ||= {})

    def normalize_version(version)
      number = version.to_s[VERSION_FORMAT, 1]
      number && "v#{number}"
    end

    def load(id, version)
      path = root.join(id, version, "package.yml")
      return nil unless File.file?(path)

      new(id, version, YAML.safe_load_file(path))
    end
  end

  def initialize(id, version, data)
    @id = id
    @version = version
    @data = data
    @definition = FormPackages::Definition.new(data)
  end

  def name = data["name"].to_s
  def description = data["description"].to_s
  def who_can_create = data["who_can_create"].to_s
  def admin_only? = who_can_create != "member"
  def event_link = data["event"]
  def actions = Array(data["on_confirm"])

  # 複製できるのは行事の申請（作ると行事が1つできる種類）だけ（開発者の決定・2026-12-06）
  def duplicable? = event_link == "new"

  # 古い版（older）の定義ファイルから見て、増えた欄となくなった欄。同じ名前の欄は引き継ぐので出さない
  def field_changes_from(older)
    mine = field_index
    theirs = older.field_index
    { from: older.version, to: version, note: data["note"].to_s,
      added: (mine.keys - theirs.keys).map { |key| mine[key] }, removed: (theirs.keys - mine.keys).map { |key| theirs[key] } }
  end

  # 入力欄の頭の名前 → { section:, field:, label: }
  def field_index
    fields_with_sections.to_h { |section, field| [ field["key"].to_s, { section: section["title"].to_s, field: field["key"].to_s, label: field["label"].to_s } ] }
  end

  # role は CircleAuthorization#role_in の値（:super_admin / :admin / :member）。
  # 管理者だけが作れる種類は、一般の部員には見せない（API 設計 §4）。
  def visible_to?(role)
    return false if role.nil?

    !admin_only? || role != :member
  end

  # 入力欄を、セクションの題と一緒に順に返す：[ [セクション, 入力欄], ... ]
  def fields_with_sections
    definition.sections.flat_map do |section|
      next [] unless section.is_a?(Hash)

      Array(section["fields"]).select { |field| field.is_a?(Hash) }.map { |field| [ section, field ] }
    end
  end
end
