require "digest"

# 書類のまとまりの検査のテストを速くする（TASK_20）。
#
# 検査のテストは、まとまり全体を一時フォルダに写し、1か所だけ壊してから検査する。
# PDF を作って確かめる3つ（用紙・文字数・試し刷り）は1回で約3秒かかり、壊していない版でも毎回やり直していた。
# そこで、版のフォルダの中身がまったく同じ（ファイルの名前と中身のハッシュが全部同じ）で、フォントも同じなら、
# 同じテストの処理の中で前に出した結果を使い回す（自動で入る値の検査に使う値も同じときだけ）。PDF の作り方は中身だけで決まるので、結果は変わらない。
# 壊した版は中身が変わるので、いつも本当に検査する。
module PdfCheckMemo
  RESULTS = {}
  LOCK = Mutex.new

  def run
    key = memo_key
    cached = LOCK.synchronize { RESULTS[key] }
    if cached
      @errors = cached.map(&:dup)
      return self
    end

    super
    LOCK.synchronize { RESULTS[key] = @errors.map { |error| error.dup.freeze }.freeze }
    self
  end

  private

  def memo_key
    dir = @version[:dir].to_s
    files = Dir.glob("**/*", File::FNM_DOTMATCH, base: dir).sort.filter_map do |name|
      path = File.join(dir, name)
      [ name, Digest::SHA256.file(path).hexdigest ] if File.file?(path)
    end
    # 自動で入る値（学部・学科の短い名前など）を差し替えた検査は、結果が変わるので別に控える（TASK_22）
    auto_values = @auto_values.for_definition(@version[:definition])
    [ @version[:kind], @version[:number], @version[:where], @font_path.to_s, files, auto_values ]
  end
end

FormPackages::PdfCheck.prepend(PdfCheckMemo)
