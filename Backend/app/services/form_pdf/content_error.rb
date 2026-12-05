module FormPdf
  # 記入内容に、PDF にできない値がある。PDF の途中で切らずに、理由（problems）を返す。
  # API では 422 にし、details に problems.map(&:to_h) を入れる前提（Notion「API 設計」のエラーの返し方）。
  class ContentError < StandardError
    attr_reader :problems

    def initialize(problems)
      @problems = problems
      super("PDF にできない値があります（#{problems.size} 件）：#{problems.first(3).map(&:to_s).join(' ')}")
    end

    def details = problems.map(&:to_h)
  end
end
