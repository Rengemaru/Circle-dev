# frozen_string_literal: true

# templates.json に載っている全テンプレートを、サンプルデータで合成する（確認用）。
#
#   docker compose -f Backend/spike/compose.yaml run --rm spike bundle exec ruby Backend/spike/generate_all.rb [--grid] [名前...]
#
# 出力：Backend/spike/output/all/<名前>.pdf（--grid なら <名前>_grid.pdf）

require "json"
require "fileutils"
require_relative "lib/overlay_pdf_generator"

ROOT = File.expand_path("../..", __dir__)
SPIKE = __dir__
FONT = ENV.fetch("SPIKE_FONT", "/usr/share/fonts/opentype/ipaexfont-mincho/ipaexm.ttf")

grid = ARGV.delete("--grid")
templates = JSON.parse(File.read(File.join(SPIKE, "templates.json")))
data = JSON.parse(File.read(File.join(SPIKE, "sample.json")))
names = ARGV.empty? ? templates.keys.reject { |k| k.start_with?("_") } : ARGV

out_dir = File.join(SPIKE, "output/all")
FileUtils.mkdir_p(out_dir)

names.each do |name|
  t = templates.fetch(name)
  generator = OverlayPdfGenerator.new(
    background: File.binread(File.join(ROOT, t.fetch("background"))),
    layout: JSON.parse(File.read(File.join(SPIKE, t.fetch("layout")))),
    font_path: FONT
  )
  pdf = grid ? generator.grid : generator.generate(data)
  path = File.join(out_dir, "#{name}#{grid ? '_grid' : ''}.pdf")
  File.binwrite(path, pdf)
  puts "#{name}: #{pdf.bytesize} bytes"
  generator.warnings.each { |w| puts "  警告: #{w}" }
end
