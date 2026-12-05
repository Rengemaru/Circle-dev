require "test_helper"

class DocumentVersionTest < ActiveSupport::TestCase
  def build_version(**attrs)
    documents(:alpha_camp_application).versions.build(
      { number: 2, kind: :save, content: { "event_name" => "架空" }, template_set: "v1", author_name: "架空 一郎" }.merge(attrs)
    )
  end

  test "架空の版は正しい" do
    assert document_versions(:alpha_camp_application_v1).valid?
  end

  test "新しい版は作れる" do
    assert build_version.save
  end

  test "版は書き換えられない" do
    version = document_versions(:alpha_camp_application_v1)
    assert_raises(ActiveRecord::ReadOnlyRecord) { version.update!(message: "書き換え") }
    assert_equal "最初の保存", version.reload.message
  end

  test "版は消せない" do
    version = document_versions(:alpha_camp_application_v1)
    assert_raises(ActiveRecord::ReadOnlyRecord) { version.destroy }
    assert DocumentVersion.exists?(version.id)
  end

  test "kind に知らない値が入らない" do
    version = build_version(kind: "draft")
    assert_not version.valid?
    assert version.errors.of_kind?(:kind, :inclusion)
  end

  test "保存と確定を区別できる" do
    assert document_versions(:alpha_camp_application_v1).kind_save?
    assert document_versions(:alpha_officer_report_v1).kind_confirm?
  end

  test "同じ書類で同じ番号の版は作れない" do
    version = build_version(number: 1)
    assert_not version.valid?
    assert_raises(ActiveRecord::RecordNotUnique) { version.save!(validate: false) }
  end

  test "template_set は v1 のような版の名前" do
    assert build_version(template_set: "v12").valid?
    %w[2026 1 V1 v ver1].each do |bad|
      assert_not build_version(template_set: bad).valid?, "#{bad} が通ってしまった"
    end
  end

  test "記入内容は中身ごと持てる" do
    version = build_version(content: { "event_name" => "架空", "days" => [ { "date" => "2026-08-01" } ] })
    version.save!
    assert_equal "2026-08-01", version.reload.content["days"].first["date"]
  end

  test "作成者は空でもよい（アカウントが消えたとき）" do
    assert build_version(author_id: nil).valid?
  end
end
