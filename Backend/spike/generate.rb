# frozen_string_literal: true

# TASK_00 PDF オーバーレイ方式の検証スクリプト。
#
# リポジトリのルートで（Docker 経由）:
#   docker compose -f Backend/spike/compose.yaml run --rm spike bundle exec ruby Backend/spike/generate.rb
#   docker compose -f Backend/spike/compose.yaml run --rm spike bundle exec ruby Backend/spike/generate.rb --grid
#
# オプション:
#   --grid                 背景に 10pt グリッドと座標ラベル、layout の枠（赤）を重ねた PDF を出す
#   --overflow F=MODE      項目 F の overflow を一時的に上書き（例: --overflow purpose=truncate）。複数可
#   --background PATH      背景 PDF（既定: Docs/forms/pdf/③-01_行事・集会等参加願（学内）.pdf）
#   --layout PATH          配置 JSON（既定: Backend/spike/layouts/sankanegai_gakunai.json）
#   --data PATH            サンプルデータ（既定: Backend/spike/sample.json）
#   --font PATH            埋め込む TrueType フォント（既定: 環境変数 SPIKE_FONT か IPAex明朝）
#   --out PATH             出力先（既定: Backend/spike/output/overlay.pdf か grid.pdf）

require "json"
require "optparse"
require "fileutils"
require_relative "lib/overlay_pdf_generator"

ROOT = File.expand_path("../..", __dir__)
SPIKE = __dir__

options = {
  grid: false,
  overflow: {},
  background: File.join(ROOT, "Docs/forms/pdf/③-01_行事・集会等参加願（学内）.pdf"),
  layout: File.join(SPIKE, "layouts/sankanegai_gakunai.json"),
  data: File.join(SPIKE, "sample.json"),
  font: ENV.fetch("SPIKE_FONT", "/usr/share/fonts/opentype/ipaexfont-mincho/ipaexm.ttf"),
  out: nil
}

OptionParser.new do |o|
  o.on("--grid") { options[:grid] = true }
  o.on("--overflow FIELD=MODE") do |v|
    field, mode = v.split("=", 2)
    options[:overflow][field] = mode
  end
  o.on("--background PATH") { |v| options[:background] = v }
  o.on("--layout PATH") { |v| options[:layout] = v }
  o.on("--data PATH") { |v| options[:data] = v }
  o.on("--font PATH") { |v| options[:font] = v }
  o.on("--out PATH") { |v| options[:out] = v }
end.parse!

[ options[:background], options[:layout], options[:font] ].each do |path|
  abort "見つからない: #{path}" unless File.exist?(path)
end

generator = OverlayPdfGenerator.new(
  background: File.binread(options[:background]),
  layout: JSON.parse(File.read(options[:layout])),
  font_path: options[:font]
)

if options[:grid]
  pdf = generator.grid
  out = options[:out] || File.join(SPIKE, "output/grid.pdf")
else
  data = JSON.parse(File.read(options[:data]))
  pdf = generator.generate(data, overflow_overrides: options[:overflow])
  out = options[:out] || File.join(SPIKE, "output/overlay.pdf")
end

FileUtils.mkdir_p(File.dirname(out))
File.binwrite(out, pdf)

puts "背景: #{File.basename(options[:background])}（#{File.size(options[:background])} bytes）"
puts "出力: #{out.sub("#{ROOT}/", "")}（#{pdf.bytesize} bytes）"
generator.warnings.each { |w| puts "警告: #{w}" }
