require "test_helper"

class SettingTest < ActiveSupport::TestCase
  test "保存期限の年数を数字で返す" do
    assert_equal 5, Setting.retention_years
  end

  test "key は重複できない" do
    setting = Setting.new(key: "retention_years", value: "6")
    assert_not setting.valid?
    assert_raises(ActiveRecord::RecordNotUnique) { setting.save!(validate: false) }
  end

  test "key と value は必須" do
    assert_not Setting.new(key: "", value: "1").valid?
    assert_not Setting.new(key: "x", value: "").valid?
  end

  test "初期データで保存期限の年数が 5 になる" do
    Setting.delete_all
    load Rails.root.join("db/seeds.rb")
    assert_equal 5, Setting.retention_years

    load Rails.root.join("db/seeds.rb")
    assert_equal 1, Setting.where(key: "retention_years").count, "2回動かしても1行のまま"
  end
end
