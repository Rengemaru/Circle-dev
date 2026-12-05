require "digest"
require "yaml"

# 版ごとの中身の指紋（ファイルから計算した値）。
# 「古い版は上書きしない」を機械に守らせるため、版を足したときに指紋を fingerprints.yml に控え、
# 検査のたびに計算し直して比べる。1文字でも変わる、ファイルが増える・減る・名前が変わると、指紋が変わる。
module FormPackages
  module Fingerprint
    # Mac が勝手に作るファイル。リポジトリには入らないので、指紋にも検査にも含めない
    IGNORED_FILES = %w[.DS_Store].freeze

    module_function

    # 版のフォルダ1つの指紋（"sha256:" ＋ 64文字）
    def of(dir)
      digest = Digest::SHA256.new
      files_in(dir).each do |path|
        digest << path << "\0" << Digest::SHA256.file(File.join(dir, path)).hexdigest << "\n"
      end
      "sha256:#{digest.hexdigest}"
    end

    # 版のフォルダの中のファイル（フォルダからの相対パス、並べ替えずみ）
    def files_in(dir)
      Dir.glob("**/*", File::FNM_DOTMATCH, base: dir.to_s)
         .reject { |path| IGNORED_FILES.include?(File.basename(path)) || File.directory?(File.join(dir, path)) }
         .sort
    end

    # fingerprints.yml を読む（"種類/v1" → 指紋）。ファイルがなければ空
    def load(path)
      return {} unless File.exist?(path)

      data = YAML.safe_load_file(path)
      data.is_a?(Hash) ? data : {}
    end

    # 控えていない版の指紋だけを書き足す。控えてある指紋は書き換えない
    def record_missing(root, path)
      recorded = load(path)
      added = {}
      Dir.glob("*/v*", base: root.to_s).sort.each do |name|
        next unless File.directory?(File.join(root, name)) && !recorded.key?(name)

        added[name] = of(File.join(root, name))
      end
      write(path, recorded.merge(added)) if added.any?
      added
    end

    def write(path, fingerprints)
      lines = [
        "# 版ごとの中身の指紋。bin/rails form_packages:fingerprint が、新しい版の分だけ書き足す。",
        "# 手で書き換えない。控えた版のファイルを変えると、検査（bin/rails form_packages:check とテスト）に落ちる。",
        "# 様式や定義ファイルを直したいときは、その版を触らず、新しい版（v2 など）のフォルダを足す。"
      ]
      fingerprints.sort.each { |name, value| lines << "#{name}: #{value}" }
      File.write(path, lines.join("\n") + "\n")
    end
  end
end
