require "test_helper"

# 試し刷り用データ（sample.json）に、実在の人の情報が入っていないことを確かめる。
# 架空の値の決まり：氏名の名字は下の作り名、学生番号は X ＋ 7桁（本物は7桁の数字なので必ず違う）、
# 電話番号は 0 を並べた形、メールアドレスは書かない。
class FormPackages::SampleDataTest < ActiveSupport::TestCase
  FICTIONAL_SURNAMES = %w[架空 見本 仮名 例示 試験 模擬 代理 参考 標本 雛形].freeze
  SAMPLES = Dir.glob(FormPackages::Checker.default_root.join("*/v*/sample.json")).sort

  test "試し刷り用データが6つ以上ある" do
    assert_operator SAMPLES.size, :>=, 6
  end

  test "メールアドレスが入っていない" do
    SAMPLES.each do |path|
      assert_no_match(/[\w.+-]+@[\w-]+\.[\w.-]+/, File.read(path), "#{path} にメールアドレスらしい文字がある")
    end
  end

  test "人の名前・学生番号・電話番号が架空の形になっている" do
    SAMPLES.each do |path|
      each_value(JSON.parse(File.read(path))) do |key, value|
        next unless value.is_a?(String) && !value.empty?

        if person_name?(key)
          assert FICTIONAL_SURNAMES.any? { |s| value.start_with?(s) }, "#{path} の #{key}「#{value}」が架空の名前の形ではない"
        elsif key.end_with?("student_id") || (key == "position" && value.match?(/\d/))
          assert_match(/\AX\d{7}\z/, value, "#{path} の #{key} が架空の学生番号（X ＋ 7桁）ではない")
        elsif key.end_with?("phone", "_tel")
          assert_match(/\A0[0-9]0-0000-000\d\z|\A000-000-0000\z/, value, "#{path} の #{key} が架空の電話番号ではない")
        end
      end
    end
  end

  private

  def person_name?(key)
    key == "name" || (key.end_with?("_name") && !%w[circle_name event_name].include?(key))
  end

  def each_value(value, key = nil, &block)
    case value
    when Hash then value.each { |k, v| each_value(v, k, &block) }
    when Array then value.each { |v| each_value(v, key, &block) }
    else yield key, value
    end
  end
end
