# 書類の版（保存と確定のたびに1行）。書き換えない・消さない。
# 違いは保存せず、表示のときに隣り合う2つの版を比べて作る。
class DocumentVersion < ApplicationRecord
  include AppendOnly

  TEMPLATE_SET_FORMAT = /\Av[0-9]+\z/

  belongs_to :document, inverse_of: :versions
  belongs_to :author, class_name: "User", optional: true
  has_many :people, -> { order(:list, :position) }, class_name: "VersionPerson", inverse_of: :document_version

  # save：保存、confirm：確定（save は Rails のメソッド名とぶつかるので kind_save? の形で使う）
  enum :kind, { save: "save", confirm: "confirm" }, prefix: true, validate: true

  validates :number, numericality: { only_integer: true, greater_than: 0 },
                     uniqueness: { scope: :document_id }
  # 様式の版の名前（form_packages/<kind>/v1 の v1）
  validates :template_set, format: { with: TEMPLATE_SET_FORMAT }
end
