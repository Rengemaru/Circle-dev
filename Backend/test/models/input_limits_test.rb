require "test_helper"

# 書類に自動で入る値の、入口の上限（InputLimits。TASK_22、開発者の決定・2026-12-06）
class InputLimitsTest < ActiveSupport::TestCase
  test "電話番号は、半角数字をハイフンで3つに区切り、区切りは1〜5桁、数字は合わせて10〜11桁" do
    %w[090-1234-5678 084-936-2111 03-1234-5678 01234-5-6789 000-0000-0001].each do |phone|
      assert_match InputLimits::PHONE_FORMAT, phone
    end
    %w[09012345678 090-1234 090-1234-5678-9 090-123-456 090-12345-67890 ０９０-1234-5678 090－1234－5678 123456-7-890].each do |phone|
      assert_no_match InputLimits::PHONE_FORMAT, phone
    end
  end

  test "部員の氏名は17字まで、電話番号は区切った形（空はよい）" do
    user = users(:member)
    user.name = "架" * 17
    user.phone = ""
    assert user.valid?
    user.name = "架" * 18
    user.phone = "0000000003"
    assert_not user.valid?
    assert user.errors.of_kind?(:name, :too_long)
    assert user.errors.of_kind?(:phone, :invalid)
  end

  test "団体名は20字まで、部室番号は10字まで" do
    circle = circles(:alpha)
    circle.name = "架" * 20
    circle.room_number = "1" * 10
    assert circle.valid?
    circle.name = "架" * 21
    circle.room_number = "1" * 11
    assert_not circle.valid?
    assert circle.errors.of_kind?(:name, :too_long)
    assert circle.errors.of_kind?(:room_number, :too_long)
  end

  test "顧問は氏名17字・職名20字まで、電話番号は区切った形" do
    advisor = advisors(:alpha_advisor)
    advisor.assign_attributes(name: "架" * 17, title: "職" * 20, phone: nil)
    assert advisor.valid?
    advisor.assign_attributes(name: "架" * 18, title: "職" * 21, phone: "000")
    assert_not advisor.valid?
    assert_equal %i[name phone title], advisor.errors.attribute_names.sort
  end

  test "その他の役員の役名は10字まで" do
    officer = officers(:alpha_other)
    officer.title = "役" * 10
    assert officer.valid?
    officer.title = "役" * 11
    assert_not officer.valid?
    assert officer.errors.of_kind?(:title, :too_long)
  end
end
