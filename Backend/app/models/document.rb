# 書類（行事の申請、報告、役員届、入部届など）。
#
# kind は DB の選択肢として固定しない。書類のまとまり（Backend/form_packages/<kind>/）の名前と同じ、
# 半角の英小文字・数字・アンダーバーだけを受け付ける。種類を足すときに DB を変えなくて済むようにするため。
class Document < ApplicationRecord
  KIND_FORMAT = /\A[a-z0-9_]+\z/

  belongs_to :circle
  belongs_to :created_by, class_name: "User", optional: true
  belongs_to :event, optional: true
  belongs_to :autosave_author, class_name: "User", optional: true

  # 版は消さないので dependent は付けない。書類を消すときは DB の外部キー（ON DELETE CASCADE）が版も消す。
  has_many :versions, -> { order(:number) }, class_name: "DocumentVersion", inverse_of: :document

  validates :kind, presence: true, format: { with: KIND_FORMAT, allow_blank: true }

  def confirmed?
    confirmed_at.present?
  end

  def latest_version
    versions.last
  end
end
