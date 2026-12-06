require "test_helper"

# 学生番号の最初の2桁から学部・学科を引く（GET /api/v1/departments/:code）。
class DepartmentsTest < ActionDispatch::IntegrationTest
  teardown { Department.table = nil }

  test "学生番号の最初の2桁から学部・学科を引ける" do
    Department.table = { "35" => { "faculty" => "架空学部", "department" => "架空学科", "faculty_short" => "架空", "department_short" => "架空" } }
    sign_in_as users(:unaffiliated)
    get "/api/v1/departments/35"
    assert_response :ok
    assert_equal({ "code" => "35", "faculty" => "架空学部", "department" => "架空学科" }, json["department"])
  end

  test "対応表にない番号と、2桁の数字でないものは 404" do
    Department.table = { "35" => { "faculty" => "架空学部", "department" => "架空学科", "faculty_short" => "架空", "department_short" => "架空" } }
    sign_in_as users(:unaffiliated)
    %w[99 3 355 ab].each do |code|
      get "/api/v1/departments/#{code}"
      assert_response :not_found, code
      assert_equal "not_found", error_code
    end
  end

  test "対応表のファイル（config/departments.yml）をそのまま読める" do
    assert_kind_of Hash, Department.table
  end
end
