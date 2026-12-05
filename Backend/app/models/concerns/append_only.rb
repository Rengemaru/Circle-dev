# 追記だけの表（書類の版、操作の記録）に付ける。
# 一度保存した行は読むだけになり、update や destroy をすると ActiveRecord::ReadOnlyRecord になる。
#
# 例外：アカウントを消したときに作成者のひもを空にするのは、DB の外部キー（ON DELETE SET NULL）が行う。
# 「残さない」の人の名前を匿名にする自動処理は、update_all で行う（行の中身は書き換えない約束の例外として、その処理だけに限る）。
module AppendOnly
  extend ActiveSupport::Concern

  def readonly?
    persisted? || super
  end
end
