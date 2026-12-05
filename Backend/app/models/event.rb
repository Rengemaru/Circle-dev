# 行事。行事の申請と、報告書・会計報告の書類をつなぐ。
# name・start_at・end_at は一覧と検索のための写し（正は書類の最新の版）。
class Event < ApplicationRecord
  belongs_to :circle
  belongs_to :created_by, class_name: "User", optional: true
  has_many :documents
end
