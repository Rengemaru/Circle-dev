require "test_helper"

class DocumentTest < ActiveSupport::TestCase
  test "架空の書類は正しい" do
    assert documents(:alpha_camp_application).valid?
  end

  test "書類の種類は DB で固定しない（新しい種類の名前でも作れる）" do
    document = Document.new(circle: circles(:alpha), kind: "brand_new_kind_2030")
    assert document.valid?
    assert document.save
  end

  test "書類の種類は必須で、半角の英小文字・数字・アンダーバーだけ" do
    assert_not Document.new(circle: circles(:alpha), kind: "").valid?
    %w[行事の申請 Event-App event\ app].each do |bad|
      assert_not Document.new(circle: circles(:alpha), kind: bad).valid?, "#{bad} が通ってしまった"
    end
  end

  test "自動保存の控えを中身ごと持てる" do
    document = documents(:alpha_camp_application)
    assert_equal "架空の夏合宿（控え）", document.autosave["event_name"]
    assert_equal users(:member), document.autosave_author
    assert document.autosave_at.present?
  end

  test "確定ずみかどうか" do
    assert documents(:alpha_officer_report).confirmed?
    assert_not documents(:alpha_camp_application).confirmed?
  end

  test "版を番号の順に返す" do
    document = documents(:alpha_camp_application)
    document.versions.create!(number: 2, kind: :save, content: {}, template_set: "v1", author_name: "架空 一郎")
    assert_equal [ 1, 2 ], document.versions.map(&:number)
    assert_equal 2, document.latest_version.number
  end

  test "書類を消すと版と版の中の人も消える（保存期限の自動処理のため）" do
    document = documents(:alpha_camp_application)
    version_id = document_versions(:alpha_camp_application_v1).id
    document.destroy!
    assert_not DocumentVersion.exists?(version_id)
    assert_not VersionPerson.exists?(document_version_id: version_id)
  end
end
