require "test_helper"

# 表の id は全部 UUID（Notion「DB 設計」§3、TASK_08 の決定）。ひも（…_id）も UUID。
class UuidTest < ActiveSupport::TestCase
  UUID_FORMAT = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

  # Rails が持つ内部の表は対象外
  def app_tables
    ActiveRecord::Base.connection.tables - %w[schema_migrations ar_internal_metadata]
  end

  test "13の表がある" do
    assert_equal 13, app_tables.size
  end

  test "全部の表の id が UUID で、DB が gen_random_uuid() で作る" do
    connection = ActiveRecord::Base.connection
    app_tables.each do |table|
      id = connection.columns(table).find { |column| column.name == "id" }
      assert_equal :uuid, id.type, "#{table}.id が UUID でない"
      assert_equal "gen_random_uuid()", id.default_function, "#{table}.id の作り方が違う"
    end
  end

  test "全部のひも（…_id）と外部キーの列が UUID" do
    connection = ActiveRecord::Base.connection
    app_tables.each do |table|
      connection.columns(table).select { |column| column.name.end_with?("_id") }.each do |column|
        next if column.name.in?(%w[student_id]) # 学生番号は主キーでもひもでもない（7桁の文字）

        assert_equal :uuid, column.type, "#{table}.#{column.name} が UUID でない"
      end
      connection.foreign_keys(table).each do |foreign_key|
        column = connection.columns(table).find { |c| c.name == foreign_key.column }
        assert_equal :uuid, column.type, "#{table}.#{foreign_key.column} の外部キーが UUID でない"
      end
    end
  end

  test "作った行の id は UUID の形" do
    circle = Circle.create!(name: "架空サークルU")
    assert_match UUID_FORMAT, circle.id
    assert_match UUID_FORMAT, users(:president).id
  end

  test "並べ方を書かないときは作った順（UUID の並びには意味がないため）" do
    older = Circle.create!(name: "架空サークル古", created_at: 2.days.ago)
    newer = Circle.create!(name: "架空サークル新", created_at: 1.day.from_now)
    assert_equal older, Circle.where(id: [ older.id, newer.id ]).first
    assert_equal newer, Circle.where(id: [ older.id, newer.id ]).last
    assert_equal newer, Circle.last
  end
end
