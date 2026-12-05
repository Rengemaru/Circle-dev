module FormPdf
  # PDF にできなかった理由1つ。保存と確定のときに API の 422 の details へそのまま入れられるよう、機械で読める形にする。
  #   code     … 理由の種類（下の CODES）
  #   field    … 項目名（配置データのキー。例：purpose、participants）
  #   row      … 並びの何行目か（1 始まり。名簿なら2枚目の1人目は 61）。並びでなければ nil
  #   column   … 並びの1行の中の項目（例：name）。並びでなければ nil
  #   template … 様式の名前（例：sankanegai_meibo）
  #   sheet    … その様式の何枚目か（1 始まり）
  #   message  … 人が読む理由（日本語）
  Problem = Data.define(:code, :field, :row, :column, :template, :sheet, :message) do
    def initialize(code:, message:, field: nil, row: nil, column: nil, template: nil, sheet: nil)
      super
    end

    def to_h = { code:, field:, row:, column:, template:, sheet:, message: }.compact
    def to_s = "[#{[ template, sheet && "#{sheet}枚目", field, row && "#{row}行目", column ].compact.join(' / ')}] #{message}"
  end

  # Problem の code に入る言葉
  Problem::CODES = {
    "too_long" => "8pt まで縮めても枠に入らない",
    "too_many_rows" => "様式の行が足りない",
    "no_row_numbers" => "この版の様式は2枚目の番号を書けない",
    "invalid_value" => "値の形が欄に合わない（日付・数字など）",
    "unknown_layout" => "配置データに知らない書き方がある（まとまりの直しが要る）"
  }.freeze
end
