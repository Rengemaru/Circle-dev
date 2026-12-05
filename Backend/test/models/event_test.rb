require "test_helper"

class EventTest < ActiveSupport::TestCase
  test "架空の行事は正しい" do
    assert events(:alpha_camp).valid?
  end

  test "行事から申請と報告の書類をたどれる" do
    assert_includes events(:alpha_camp).documents, documents(:alpha_camp_application)
  end

  test "作った人は空でもよい（アカウントが消えたとき）" do
    event = events(:alpha_camp)
    event.created_by = nil
    assert event.valid?
  end
end
