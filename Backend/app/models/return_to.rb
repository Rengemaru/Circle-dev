# ログイン後の戻り先（?return_to=）の決まり（TASK_08 の決定6、「画面の一覧と流れ」§7-3）。
#
# 自分のサイトの画面のパスだけ許す。ほかのサイトへ送られる「開いたリダイレクト」を防ぐため。
# 許すもの：/ で始まり、// や /\ で始まらず、空白・制御文字・\ を含まず、外のホストを持たないパス。
# API（/api/...）には戻さない。合わないものは全部 / にする。
module ReturnTo
  DEFAULT = "/".freeze
  MAX_LENGTH = 2048

  def self.sanitize(value)
    return DEFAULT unless value.is_a?(String)
    return DEFAULT if value.empty? || value.length > MAX_LENGTH
    return DEFAULT unless value.start_with?("/")
    return DEFAULT if value.start_with?("//") || value.include?("\\")
    return DEFAULT if value.match?(/[[:space:][:cntrl:]]/)
    return DEFAULT if URI.decode_www_form_component(value).match?(/[[:cntrl:]]/)

    uri = URI.parse(value)
    return DEFAULT if uri.scheme || uri.host
    return DEFAULT if uri.path == "/api" || uri.path.start_with?("/api/")

    value
  rescue URI::InvalidURIError, ArgumentError
    DEFAULT
  end
end
