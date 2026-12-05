require "test_helper"

class VersionPersonTest < ActiveSupport::TestCase
  test "架空の版の中の人は正しい" do
    assert version_people(:camp_participant_1).valid?
  end

  test "list に知らない値が入らない" do
    person = version_people(:camp_participant_1)
    person.list = "guests"
    assert_not person.valid?
    assert person.errors.of_kind?(:list, :inclusion)
  end

  test "本人へのひもは空でもよい" do
    person = version_people(:camp_participant_1)
    person.user = nil
    assert person.valid?
  end

  test "最初は匿名でない" do
    assert_not VersionPerson.new.anonymized?
  end

  test "その並びだけの項目を持てる" do
    assert_equal "架空学科", version_people(:camp_participant_1).extra["department"]
  end
end
