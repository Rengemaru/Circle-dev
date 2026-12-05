require "test_helper"

# 計算の式（Notion「書類のまとまりの設計」§6-5）。
class Documents::CalculationsTest < ActiveSupport::TestCase
  Calc = Documents::Calculations

  test "duration：同じ日なら時間と分、日をまたぐなら日数だけ（開始の日と終了の日を両方数える）" do
    assert_equal({ "d_hours" => "4", "d_minutes" => "30", "d_days" => "" }, Calc.duration("d", "2027-05-15T13:00", "2027-05-15T17:30"))
    assert_equal({ "d_hours" => "2", "d_minutes" => "0", "d_days" => "" }, Calc.duration("d", "2027-05-15T13:00", "2027-05-15T15:00"))
    assert_equal({ "d_hours" => "", "d_minutes" => "", "d_days" => "3" }, Calc.duration("d", "2027-08-01T09:00", "2027-08-03T17:00"))
    assert_equal({ "d_hours" => "", "d_minutes" => "", "d_days" => "2" }, Calc.duration("d", "2027-08-01T23:00", "2027-08-02T01:00"))
  end

  test "duration：空・読めない日時・終了が開始より前のときは、3つとも空" do
    empty = { "d_hours" => "", "d_minutes" => "", "d_days" => "" }
    assert_equal empty, Calc.duration("d", nil, "2027-05-15T17:30")
    assert_equal empty, Calc.duration("d", "あした", "2027-05-15T17:30")
    assert_equal empty, Calc.duration("d", "2027-05-15T17:30", "2027-05-15T13:00")
  end

  test "fiscal_year：4月始まりの令和の年度" do
    assert_equal 9, Calc.fiscal_year("2027-04-01")
    assert_equal 8, Calc.fiscal_year("2027-03-31")
    assert_nil Calc.fiscal_year("")
  end

  test "count：空の行は数えない" do
    assert_equal 2, Calc.count([ { "name" => "架空 一郎" }, nil, { "name" => "架空 二郎" } ])
    assert_equal 0, Calc.count(nil)
  end

  test "お金の合計：費目の合計 − 収入。金額が1つも入っていなければ空" do
    field = { "items" => { "transport" => "交通費", "other" => "その他" }, "income" => true }
    assert_equal 4000, Calc.money_total("b", field, { "b_transport_amount" => 3000, "b_other_amount" => 1200, "b_income_amount" => 200 })
    assert_equal 3000, Calc.money_total("b", field, { "b_transport_amount" => 3000 })
    assert_nil Calc.money_total("b", field, {})
    assert_nil Calc.money_total("b", field, { "b_transport_amount" => "たくさん" })
  end

  test "N日目の日付：開始の日から数え、終了の日より後は空" do
    field = { "from" => "start_at", "to" => "end_at", "max_days" => 3 }
    assert_equal({ "s_day1_date" => "2027-08-01", "s_day2_date" => "2027-08-02", "s_day3_date" => "" },
                 Calc.schedule_dates("s", field, { "start_at" => "2027-08-01T09:00", "end_at" => "2027-08-02T17:00" }))
    assert_equal({ "s_day1_date" => "", "s_day2_date" => "", "s_day3_date" => "" }, Calc.schedule_dates("s", field, {}))
  end
end
