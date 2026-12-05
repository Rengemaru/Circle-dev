require "test_helper"

class CircleBlockTest < ActiveSupport::TestCase
  test "架空のブロックは正しい" do
    assert circle_blocks(:staff_blocked_by_alpha).valid?
  end

  test "同じサークルで同じ人を2回ブロックできない" do
    block = CircleBlock.new(circle: circles(:alpha), user: users(:staff), blocked_by: users(:vice_president))
    assert_not block.valid?
    assert_raises(ActiveRecord::RecordNotUnique) { block.save!(validate: false) }
  end

  test "ほかのサークルなら同じ人をブロックできる" do
    assert CircleBlock.new(circle: circles(:beta), user: users(:staff)).valid?
  end
end
