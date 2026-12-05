# 定義ファイル（package.yml）に書ける言葉の一覧。
# 部品・値の出どころ・動き・計算は、ここに書いたものだけが使える（開発者の決定・2026-12-05）。
# 新しい部品や動きを足すときは、画面やPDFのプログラムを書いてから、ここに1行足す。
# くわしくは Notion の「書類のまとまりの設計」§6。
module FormPackages
  module Catalog
    # 項目名・種類の名前・ファイル名に使える文字（半角の英小文字・数字・アンダーバー）
    NAME_FORMAT = /\A[a-z0-9_]+\z/

    # 定義ファイルの一番上に書ける項目
    TOP_KEYS = %w[id version name description who_can_create note event auto sections computed on_confirm templates].freeze
    REQUIRED_TOP_KEYS = %w[id version name who_can_create note sections templates].freeze

    # 誰が作れるか（admin ＝ 部長・副部長だけ、member ＝ 部員みんな）
    WHO_CAN_CREATE = %w[admin member].freeze

    # 行事とのつながり（new ＝ 作ると行事が1つできる、confirmed ＝ 申請が確定した行事からだけ作れる）
    EVENT_LINKS = %w[new confirmed].freeze

    # 入力欄の共通の書き方
    COMMON_FIELD_KEYS = %w[key label type required help default].freeze

    # 部品（type に書ける言葉）。
    #   extra    … その部品だけに書ける項目
    #   required … その部品で必ず書く項目
    #   value    … 値の形（scalar ＝ 1つの値、person ＝ 1人、list ＝ 人や行の並び）
    #
    # 上限（TASK_05 の決定・2026-12-05）：
    #   max_length … 入力画面で止める全角文字数。紙の上で 8pt まで縮めて入る数で、同じ項目は一番狭い枠に合わせる
    #   max_amount … 金額の上限（9,999,999 円）
    PARTS = {
      "text" => { extra: %w[max_length], required: %w[max_length], value: :scalar },
      "textarea" => { extra: %w[max_length], required: %w[max_length], value: :scalar },
      "number" => { extra: %w[min max], required: [], value: :scalar },
      "date" => { extra: [], required: [], value: :scalar },
      "datetime" => { extra: [], required: [], value: :scalar },
      "select" => { extra: %w[options], required: %w[options], value: :scalar },
      "checkboxes" => { extra: %w[options], required: %w[options], value: :scalar },
      # 部員から1人選ぶ。parts に書いた分だけ <key>_<part> の項目を出す
      "person" => { extra: %w[parts], required: %w[parts], value: :person },
      # 顧問から選ぶ。allow_free_text: true なら手入力もでき、そのとき警告を出す（手入力の上限は max_length）
      "advisor" => { extra: %w[allow_free_text max_length], required: [], value: :scalar },
      # 部員から何人か選ぶ。値は [{ student_id, name }, ...] の並び。人数の上限はない（紙が足りなければ様式の split で次の紙に分ける）
      "member_list" => { extra: %w[candidates columns], required: %w[candidates columns], value: :list },
      # 自動で並ぶ一覧で、画面では直さない
      "roster" => { extra: %w[source columns], required: %w[source columns], value: :list },
      # 日ごとの「時刻と予定」の行。<key>_day<N> と <key>_day<N>_date を出す。
      # max_length は { time: 字数, plan: 字数 }
      "daily_schedule" => { extra: %w[from to max_days max_rows max_length], required: %w[from to max_days max_rows max_length], value: :list },
      # 費目ごとの金額・内訳・財源と収入。<key>_<費目>_amount などを出す。
      # max_length は { detail: 費目の内訳の字数, income_detail: 収入の内訳の字数（income: true のとき） }
      "money_table" => { extra: %w[items funding income max_amount max_length], required: %w[items max_amount max_length], value: :list }
    }.freeze

    # person の parts に書けるもの
    PERSON_PARTS = %w[faculty department student_id name phone].freeze

    # 名簿の列に書けるもの（member_list と roster の columns）
    LIST_COLUMNS = %w[student_id name role position phone].freeze

    # daily_schedule の1行の中身
    SCHEDULE_COLUMNS = %w[time plan].freeze

    # money_table の max_length に書けるもの
    MONEY_TEXTS = %w[detail income_detail].freeze

    # 値の出どころ（auto と default に書ける言葉）。値の形も書いておく
    SOURCES = {
      "circle.name" => :scalar,                # 団体名
      "circle.short_name" => :scalar,          # 略称（10字まで。空なら団体名）。部室借用誓約書の本文だけに使う
      "circle.room_number" => :scalar,         # 部室番号
      "circle.advisor" => :scalar,             # 顧問（並びの1人目の氏名）
      "circle.president" => :person,           # 部長
      "circle.officers" => :list,              # 役員（7行。上から詰めて並べる）
      # 役員を役職で決まった行に並べる（7行）。1 顧問、2 部長、3・4 副部長（1人なら3行目だけ）、5 会計、
      # 6・7 その他（kind が other の人。役名は title）。その役職の人がいない行は空（null）
      "circle.officer_rows" => :list,
      "circle.members" => :list,               # 在籍中の部員（学生番号の順）
      "circle.pending_entry" => :list,         # 入部届がまだの人
      "circle.pending_withdrawal" => :list,    # 退部届がまだの人
      "me" => :person,                         # 作る人
      "today" => :scalar                       # 今日
    }.freeze

    # event.<項目名> … 確定した申請の同じ項目（行事とのつながりが confirmed の書類だけ）
    # previous.<項目名> … 同じ種類の前の確定ずみ書類の値
    SOURCE_PREFIXES = %w[event previous].freeze

    # 確定したときの動き。確定を取り消すと元に戻す
    ACTIONS = {
      "mark_entry_form" => "載せた人の入部届の印を「届に載せた」にする",
      "mark_withdrawal_form" => "載せた人の退部届の印を「届に載せた」にし、在籍中の人は退部にする",
      "sync_event" => "行事の一覧用の写し（行事名・日時）を更新する"
    }.freeze

    # 計算（computed に書ける言葉）。args は必ず書く項目
    CALCS = {
      "count" => { args: %w[of], outputs: [ "" ] },                              # 並びの人数
      "duration" => { args: %w[from to], outputs: %w[_hours _minutes _days] },  # 開始から終了までの長さ
      "fiscal_year" => { args: %w[of], outputs: [ "" ] }                         # 日付から年度（令和の年、4月始まり）
    }.freeze

    # 条件（when）に書ける言葉
    CONDITION_OPERATORS = %w[equals present more_than].freeze
    CONDITION_GROUPS = %w[all any].freeze

    # 様式の書き方
    TEMPLATE_KEYS = %w[file title when split].freeze
    SPLIT_KEYS = %w[list per_sheet].freeze

    # 版のフォルダに置けるもの
    VERSION_FILES = %w[package.yml sample.json templates].freeze

    # まとまりのフォルダ（form_packages/）の一番上に置けるファイル
    ROOT_FILES = %w[README.md fingerprints.yml .gitattributes].freeze
  end
end
