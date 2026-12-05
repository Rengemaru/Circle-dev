require "time"

module FormPdf
  # 配置データの format：値を欄の形に変える。日付・日時は ISO 8601 の文字列（"2027-05-10" / "2027-05-10T13:30"）で受け取る。
  # 変えられない値は ArgumentError か TypeError になる（呼び出し側が invalid_value の問題にする）。
  module Formats
    WEEKDAYS = %w[日 月 火 水 木 金 土].freeze
    REIWA_OFFSET = 2018 # 2019 年 ＝ 令和1年

    TABLE = {
      "wareki_year" => ->(v) { (parse_time(v).year - REIWA_OFFSET).to_s },
      "wareki_date" => ->(v) { t = parse_time(v); "令和#{t.year - REIWA_OFFSET}年#{t.month}月#{t.day}日" },
      "wareki_date_wday" => ->(v) { t = parse_time(v); "令和#{t.year - REIWA_OFFSET}年#{t.month}月#{t.day}日（#{WEEKDAYS[t.wday]}）" },
      "month" => ->(v) { parse_time(v).month.to_s },
      "day" => ->(v) { parse_time(v).day.to_s },
      "wday" => ->(v) { WEEKDAYS[parse_time(v).wday] },
      "hour" => ->(v) { parse_time(v).hour.to_s },
      "minute" => ->(v) { format("%02d", parse_time(v).min) },
      "phone1" => ->(v) { v.to_s.split("-")[0].to_s },
      "phone2" => ->(v) { v.to_s.split("-")[1].to_s },
      "phone3" => ->(v) { v.to_s.split("-")[2].to_s },
      "yen" => ->(v) { "#{delimit(v)}円" },
      "number" => ->(v) { delimit(v) }, # 3 桁区切りだけ（「円」が様式に印字ずみの欄用）
      "people" => ->(v) { "#{Integer(v)}名" }
    }.freeze

    module_function

    def known?(name) = TABLE.key?(name)

    def apply(name, value) = TABLE.fetch(name).call(value)

    # 時刻の書いていない値は日本時間とみなす
    def parse_time(value)
      text = value.to_s
      text = "#{text}T00:00:00" if text.match?(/\A\d{4}-\d\d-\d\d\z/)
      text = "#{text}:00" if text.match?(/T\d\d:\d\d\z/)
      text = "#{text}+09:00" if text.match?(/T\d\d:\d\d:\d\d\z/)
      Time.iso8601(text)
    end

    def delimit(value)
      number = Integer(value)
      raise ArgumentError, "マイナスの金額は書けない" if number.negative?

      number.to_s.reverse.scan(/\d{1,3}/).join(",").reverse
    end
  end
end
