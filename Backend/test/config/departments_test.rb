require "test_helper"

class DepartmentsConfigTest < ActiveSupport::TestCase
  test "学部・学科の対応表の設定ファイルが読める" do
    departments = Rails.application.config_for(:departments)
    assert_kind_of Hash, departments
  end
end
