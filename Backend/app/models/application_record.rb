class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  # id は UUID で、並びに意味がない（Notion「DB 設計」§3）。
  # 並べ方を書かずに first・last などを使ったときは、作った順（created_at）にする。
  # 同じ時刻の行は id で並べて、毎回同じ順になるようにする。
  self.implicit_order_column = %w[created_at id]
end
