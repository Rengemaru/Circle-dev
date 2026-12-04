# frozen_string_literal: true

# 学内の配置から学外の配置を作る。
# 学外の様式は学内とほぼ同じで、ブロックごとに数 pt ずれているだけ
# （pdftotext -bbox で両方のラベル位置を比べて求めた）。
#
#   docker compose -f Backend/spike/compose.yaml run --rm spike ruby Backend/spike/layouts/derive_gakugai.rb

require "json"

dir = __dir__
src = JSON.parse(File.read(File.join(dir, "sankanegai_gakunai.json")))

HEADER = %w[submitted_on advisor_name responsible_faculty responsible_department
            responsible_student_id responsible_name responsible_phone].freeze
NO_SHIFT = %w[circle_name].freeze

def shift(placement, dx, dy)
  p = placement.dup
  if p["type"] == "strike"
    p["lines"] = p["lines"].map { |x1, y1, x2, y2| [ (x1 + dx).round(1), (y1 + dy).round(1), (x2 + dx).round(1), (y2 + dy).round(1) ] }
  else
    p["x"] = (p["x"] + dx).round(1)
    p["y"] = (p["y"] + dy).round(1)
  end
  p
end

out = {
  "_background" => "Docs/forms/pdf/③-02_行事・集会等参加願（学外）.pdf",
  "_note" => "derive_gakugai.rb で学内の配置から生成した。手で直さず、学内を直してから作り直すこと。"
}

src.each do |field, placements|
  next if field.start_with?("_")

  out[field] = placements.map do |pl|
    if field == "event_kind"
      # 表題は同じ位置、本文の 1 行目は右に 0.9pt・下に 2.7pt
      pl["lines"].first[1] > 600 ? shift(pl, 0, 0) : shift(pl, 0.9, -2.7)
    elsif NO_SHIFT.include?(field)
      shift(pl, 0, 0)
    elsif HEADER.include?(field)
      shift(pl, -0.9, 0)
    else
      shift(pl, -0.9, 2.7) # 表の中
    end
  end
end

path = File.join(dir, "sankanegai_gakugai.json")
File.write(path, "#{JSON.pretty_generate(out)}\n")
puts "書き出し: #{path}"
