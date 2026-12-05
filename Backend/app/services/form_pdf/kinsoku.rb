module FormPdf
  # 禁則の下ごしらえ（TASK_06 のやり方。開発者の決定・2026-12-05）。
  # Prawn は空白のない日本語を文字単位で折り返すので、行頭に「、」「。」などが来ることがある。
  # 改行してよい文字の間にだけ U+200B（ゼロ幅スペース）を入れておくと、Prawn はそこでだけ折り返す。
  # U+200B は Prawn が書くときに取り除くので、紙にも PDF の文字にも残らない。
  module Kinsoku
    ZWSP = "\u200B"
    # 行の頭に来てはいけない文字（この文字の前では改行しない）
    NO_LINE_START = "、。，．・：；？！）」』】〕｝〉》ーぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶ々ゝゞ"
    # 行の終わりに来てはいけない文字（この文字の後では改行しない）
    NO_LINE_END = "（「『【〔｛〈《"

    module_function

    def call(text)
      chars = text.to_s.chars
      out = +""
      chars.each_with_index do |char, i|
        out << char
        following = chars[i + 1]
        out << ZWSP if break_between?(char, following)
      end
      out
    end

    def break_between?(char, following)
      return false if following.nil? || char == "\n" || following == "\n"
      return false if NO_LINE_START.include?(following) || NO_LINE_END.include?(char)
      return false if char.match?(/\s/) || following.match?(/\s/) # 空白では Prawn がもともと折り返す

      !(char.ascii_only? && following.ascii_only?) # 英数字の並び（単語や番号）は切らない
    end

    def strip(text) = text.to_s.delete(ZWSP)
  end
end
