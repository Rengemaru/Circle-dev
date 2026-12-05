module Documents
  # 計算の式を書く1か所（Notion「書類のまとまりの設計」§6-5）。式を直すときはここだけ直す。
  #
  #   count        … 並びの人数（空の行は数えない）
  #   duration     … 開始から終了までの長さ。_hours / _minutes / _days の3つを出す。
  #                  同じ日なら「◯時間◯分」、日をまたぐなら「◯日間」だけ（開始の日と終了の日を両方数える）
  #   fiscal_year  … 日付から令和の年度（4月始まり）
  #   お金の合計   … (A)+(B)+(C)+(D)−(E)（費目の合計 − 収入）。金額が1つも入っていなければ空
  #   N日目の日付  … 開始の日から数える。終了の日より後の日は空
  module Calculations
    module_function

    def run(key, spec, data)
      case spec["calc"]
      when "count" then { key => count(data[spec["of"]]) }
      when "duration" then duration(key, data[spec["from"]], data[spec["to"]])
      when "fiscal_year" then { key => fiscal_year(data[spec["of"]]) }
      else {}
      end
    end

    def count(list)
      list.is_a?(Array) ? list.count(&:present?) : 0
    end

    def duration(key, from, to)
      empty = { "#{key}_hours" => "", "#{key}_minutes" => "", "#{key}_days" => "" }
      start_time = time(from)
      end_time = time(to)
      return empty if start_time.nil? || end_time.nil? || end_time < start_time

      days = (end_time.to_date - start_time.to_date).to_i + 1
      return empty.merge("#{key}_days" => days.to_s) if days > 1

      minutes = ((end_time - start_time) / 60).floor
      empty.merge("#{key}_hours" => (minutes / 60).to_s, "#{key}_minutes" => (minutes % 60).to_s)
    end

    def fiscal_year(value)
      date = time(value)&.to_date
      return nil if date.nil?

      (date.month >= 4 ? date.year : date.year - 1) - FormPdf::Formats::REIWA_OFFSET
    end

    def money_total(key, field, data)
      amounts = Array(field["items"]&.keys).map { |item| data["#{key}_#{item}_amount"] }
      income = field["income"] ? data["#{key}_income_amount"] : nil
      return nil unless (amounts + [ income ]).compact.all?(Integer) && (amounts + [ income ]).any?(Integer)

      amounts.compact.sum - income.to_i
    end

    # 何日間の行事か（開始の日と終了の日を両方数える）。分からなければ nil
    def day_count(from, to)
      start_time = time(from)
      end_time = time(to)
      return nil if start_time.nil? || end_time.nil? || end_time < start_time

      (end_time.to_date - start_time.to_date).to_i + 1
    end

    def schedule_dates(key, field, data)
      start_date = time(data[field["from"]])&.to_date
      days = day_count(data[field["from"]], data[field["to"]]) || (start_date ? 1 : 0)
      (1..field["max_days"].to_i).to_h do |day|
        [ "#{key}_day#{day}_date", day <= days ? (start_date + (day - 1)).iso8601 : "" ]
      end
    end

    # 日付・日時（ISO 8601。時刻のない値は日本時間）を読む。読めなければ nil
    def time(value)
      return nil if value.blank?

      FormPdf::Formats.parse_time(value)
    rescue ArgumentError, TypeError
      nil
    end
  end
end
