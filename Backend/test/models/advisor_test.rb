require "test_helper"

class AdvisorTest < ActiveSupport::TestCase
  test "架空の顧問は正しい" do
    assert advisors(:alpha_advisor).valid?
  end

  test "名前は必須" do
    assert_not Advisor.new(circle: circles(:alpha), name: "").valid?
  end

  test "サークルごとに複数持てる" do
    advisor = circles(:alpha).advisors.build(name: "架空 副顧問", position: 2)
    assert advisor.save
    assert_equal 2, circles(:alpha).advisors.count
  end
end
