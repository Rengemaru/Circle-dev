# 行事。行事の申請と、報告書・会計報告の書類をつなぐ。
# name・start_at・end_at は一覧と検索のための写し（正は書類の最新の版）。
class Event < ApplicationRecord
  belongs_to :circle
  belongs_to :created_by, class_name: "User", optional: true
  has_many :documents

  # 行事の申請（定義ファイルで event: new の種類の書類）
  def application = documents.find { |document| DocumentKind.ids_linked("new").include?(document.kind) }

  # 報告書（定義ファイルで event: confirmed の種類の書類）。行事1つに1つ
  def report = documents.sort_by(&:created_at).find { |document| DocumentKind.ids_linked("confirmed").include?(document.kind) }
end
