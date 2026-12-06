require "test_helper"

class DepartmentsConfigTest < ActiveSupport::TestCase
  test "学部・学科の対応表の設定ファイルが読める" do
    departments = Rails.application.config_for(:departments)
    assert_kind_of Hash, departments
  end

  test "対応表の記号は2桁の数字で、どの行にも学部名と学科名（画面用と書類用）がある" do
    departments = Rails.application.config_for(:departments).to_h.transform_keys(&:to_s)
    assert departments.any?, "対応表が空"
    departments.each do |code, entry|
      assert_match(/\A[0-9]{2}\z/, code)
      entry = entry.to_h.transform_keys(&:to_s)
      assert entry["faculty"].present?, "#{code} の学部名がない"
      assert entry["department"].present?, "#{code} の学科名がない"
      assert entry["faculty_short"].present?, "#{code} の書類に書く学部名（faculty_short）がない"
      assert entry["department_short"].present?, "#{code} の書類に書く学科名（department_short）がない"
      assert_not entry["faculty_short"].end_with?("学部"), "#{code} の書類に書く学部名は「学部」を付けない（様式に印字済み）"
      assert_not entry["department_short"].end_with?("学科"), "#{code} の書類に書く学科名は「学科」を付けない（様式に印字済み）"
    end
  end
end
