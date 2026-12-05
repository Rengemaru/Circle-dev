# 版の中の「人が並ぶ部分」の1人1行。
# アカウントを消すとき、「残す」の人は user_id だけ空にする（DB の外部キーが行う）。
# 「残さない」の人は student_id・name・extra も消して anonymized を立てる（卒業の自動処理で行う）。
class VersionPerson < ApplicationRecord
  self.table_name = "version_people"

  belongs_to :document_version, inverse_of: :people
  belongs_to :user, optional: true

  # participants：参加者、all_members：全部員、new_members：新入部員、withdrawn_members：退部者、
  # officers：役員、responsible：責任者、representative：代表者
  enum :list, {
    participants: "participants",
    all_members: "all_members",
    new_members: "new_members",
    withdrawn_members: "withdrawn_members",
    officers: "officers",
    responsible: "responsible",
    representative: "representative"
  }, validate: true

  validates :position, numericality: { only_integer: true }
end
