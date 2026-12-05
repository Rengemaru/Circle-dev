require "test_helper"

# 値の出どころ event.◯◯ / previous.◯◯（Documents::Sources）。
class Documents::SourcesTest < ActiveSupport::TestCase
  test "event.◯◯ は、その書類の行事の、確定した申請の同じ項目" do
    report = circles(:alpha).documents.create!(kind: "event_report", event: events(:alpha_autumn))
    sources = Documents::Sources.new(circle: circles(:alpha), user: users(:member), document: report)
    assert sources.known?("event.venue")
    assert_equal [ "架空キャンパス 2号館", 12, nil ], [ sources.resolve("event.venue"), sources.resolve("event.participant_count"), sources.resolve("event.no_such") ]
    assert_equal "budget", sources.record("event.budget").last
  end

  test "申請が確定していない行事・行事のない書類・document を渡さないときは nil" do
    report = circles(:alpha).documents.create!(kind: "event_report", event: events(:alpha_camp))
    assert_nil Documents::Sources.new(circle: circles(:alpha), user: users(:member), document: report).resolve("event.event_name")
    assert_nil Documents::Sources.new(circle: circles(:alpha), user: users(:member), document: documents(:alpha_officer_report)).resolve("event.event_name")
    assert_nil Documents::Sources.new(circle: circles(:alpha), user: users(:member)).resolve("event.event_name")
    assert_not Documents::Sources.new(circle: circles(:alpha), user: users(:member)).known?("other.event_name")
  end

  test "previous.◯◯ は、同じ種類でいちばん最近確定した、ほかの書類の値" do
    draft = documents(:alpha_draft_application)
    sources = Documents::Sources.new(circle: circles(:alpha), user: users(:member), document: draft)
    assert_equal "架空の確定ずみ行事", sources.resolve("previous.event_name")
    confirmed = documents(:alpha_confirmed_application)
    assert_nil Documents::Sources.new(circle: circles(:alpha), user: users(:member), document: confirmed).resolve("previous.event_name"), "自分自身は見ない"
  end
end
