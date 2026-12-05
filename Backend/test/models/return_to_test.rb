require "test_helper"

# ログイン後の戻り先（?return_to=）。自分のサイトの画面のパスだけ許し、それ以外は / にする（開いたリダイレクトを防ぐ）。
class ReturnToTest < ActiveSupport::TestCase
  test "自分のサイトの画面のパスはそのまま" do
    [ "/", "/circles/abc/documents", "/documents/12/edit?tab=2", "/admin/users#top" ].each do |path|
      assert_equal path, ReturnTo.sanitize(path)
    end
  end

  test "外の住所、// や \\ で始まるもの、空、/ で始まらないものは / にする" do
    [ nil, "", "  ", "https://evil.example/", "http://www.example.com/x", "//evil.example", "///evil.example",
      "/\\evil.example", "\\\\evil.example", "evil.example", "javascript:alert(1)", "/a\nb", "/a b",
      "/%0d%0aSet-Cookie:x", "/" + ("a" * 2100) ].each do |value|
      assert_equal "/", ReturnTo.sanitize(value), "#{value.inspect} を戻り先として通してしまう"
    end
  end

  test "API の住所には戻さない（戻るのは画面だけ）" do
    assert_equal "/", ReturnTo.sanitize("/api/v1/me")
  end

  test "文字列でないものは / にする" do
    assert_equal "/", ReturnTo.sanitize([ "/x" ])
    assert_equal "/", ReturnTo.sanitize({ "a" => "/x" })
  end
end
