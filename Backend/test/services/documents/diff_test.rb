require "test_helper"

# 行の足し引き（Documents::Diff.lines）と、版の定義ファイルが違うときの並べ方。
class Documents::DiffTest < ActiveSupport::TestCase
  def marks(before, after) = Documents::Diff.lines(before, after).map { |line| [ line[:status][0], line[:text] ] }

  test "同じ行はそのまま、足した行は増えた、抜いた行は消えた" do
    assert_equal [ %w[s a], %w[s b] ], marks(%w[a b], %w[a b])
    assert_equal [ %w[s a], %w[a x], %w[s b] ], marks(%w[a b], %w[a x b])
    assert_equal [ %w[r a], %w[s b] ], marks(%w[a b], %w[b])
    assert_equal [ %w[r a], %w[a b] ], marks(%w[a], %w[b])
    assert_equal [ %w[a a] ], marks([], %w[a])
    assert_equal [ %w[r a] ], marks(%w[a], [])
    assert_equal [], marks([], [])
  end

  test "順番を保ったまま、共通の行をできるだけ多く残す" do
    assert_equal [ %w[r a], %w[s b], %w[s c], %w[a d] ], marks(%w[a b c], %w[b c d])
    assert_equal [ %w[s a], %w[r b], %w[s c], %w[a b] ], marks(%w[a b c], %w[a c b])
  end

  test "後の版にない欄は、同じ題のセクションの最後に「消えた」として出る" do
    older = DocumentKind.new("x", "v1", { "sections" => [ { "title" => "基本", "fields" => [ { "key" => "name", "label" => "名前", "type" => "text" },
                                                                                        { "key" => "memo", "label" => "メモ", "type" => "text" } ] },
                                                         { "title" => "提出", "fields" => [ { "key" => "day", "label" => "提出日", "type" => "date" } ] } ] })
    newer = DocumentKind.new("x", "v2", { "sections" => [ { "title" => "基本", "fields" => [ { "key" => "name", "label" => "名前", "type" => "text" } ] },
                                                         { "title" => "提出", "fields" => [ { "key" => "day", "label" => "提出日", "type" => "date" } ] } ] })
    diff = Documents::Diff.new(older, { "name" => "架空", "memo" => "古い", "day" => "2027-04-01" }, newer, { "name" => "架空", "day" => "2027-04-02" })
    assert_equal [ [ "基本", %w[name memo] ], [ "提出", %w[day] ] ], diff.sections.map { |section| [ section[:title], section[:fields].map { |f| f[:field] } ] }
    assert_equal %w[same removed changed], diff.sections.flat_map { |section| section[:fields].map { |f| f[:status] } }
    assert_equal 2, diff.changed_count
  end
end
