module FormPdf
  # 定義ファイルの when（様式を出す条件）を、記入内容に当てはめる。書き方は「書類のまとまりの設計」§6-6。
  #   { field: campus, equals: 学内 } / { field: x, present: true } / { field: members, more_than: 60 }
  #   { all: [条件, ...] } / { any: [条件, ...] }
  module Condition
    module_function

    def match?(condition, data)
      return true if condition.nil?
      return condition["all"].all? { |sub| match?(sub, data) } if condition.key?("all")
      return condition["any"].any? { |sub| match?(sub, data) } if condition.key?("any")

      value = data[condition["field"]]
      if condition.key?("equals")
        value.to_s == condition["equals"].to_s
      elsif condition.key?("present")
        present?(value) == condition["present"]
      elsif condition.key?("more_than")
        amount(value) > condition["more_than"]
      else
        raise ArgumentError, "知らない条件の書き方：#{condition.inspect}"
      end
    end

    def present?(value)
      !(value.nil? || (value.respond_to?(:empty?) && value.empty?))
    end

    # 並びなら人数（空の行は数えない）、そうでなければ数字
    def amount(value)
      return value.count { |item| present?(item) } if value.is_a?(Array)

      Float(value.to_s, exception: false) || 0
    end
  end
end
