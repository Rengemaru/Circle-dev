# 定期の処理（DailyCleanupJob）と同じことを、手で動かす命令。既定は「一覧だけ」で、何も消さない。
#
#   bin/rails cleanup:graduates            … 卒業で消える人の一覧を出す
#   bin/rails cleanup:expired              … 保存期限で消える書類・行事・操作の記録の一覧を出す
#   bin/rails cleanup:graduates AS_OF=2027-05-01 … その日の 0:00（日本時間）に動いたとしての一覧（一覧だけのときに使える）
#   bin/rails cleanup:graduates EXECUTE=1  … 本当に消す（元に戻せない。消す前に件数を操作の記録に書く）
#
# 一覧には氏名と学生番号が出る。画面に出すだけで、ファイルには書かない。
namespace :cleanup do
  desc "卒業で消える人の一覧を出す（EXECUTE=1 で本当に消す）"
  task graduates: :environment do
    result = Cleanup::Graduation.new(**CleanupTask.options).call
    CleanupTask.print_graduation(result)
  end

  desc "保存期限で消える書類・行事・操作の記録の一覧を出す（EXECUTE=1 で本当に消す）"
  task expired: :environment do
    result = Cleanup::Retention.new(**CleanupTask.options).call
    CleanupTask.print_retention(result)
  end
end

module CleanupTask
  module_function

  def options
    execute = ENV["EXECUTE"] == "1"
    as_of = ENV["AS_OF"].presence
    abort "AS_OF は一覧だけのときに使えます（EXECUTE=1 と一緒には使えません）" if execute && as_of
    now = as_of ? Cleanup::ZONE.parse(as_of) || abort("AS_OF は 2027-05-01 の形で書いてください") : Time.current
    { dry_run: !execute, now: now }
  end

  def heading(result)
    puts result.dry_run ? "【一覧だけ。何も消していません】本当に消すときは EXECUTE=1 を付けます" : "【消しました】"
    puts "基準の時刻：#{result.as_of.strftime('%Y-%m-%d %H:%M')}（日本時間）"
  end

  def print_graduation(result)
    heading(result)
    puts "卒業で消える人：#{result.targets.size} 人"
    result.targets.each do |target|
      circles = target.circles.any? ? target.circles.join("・") : "所属なし"
      puts "  #{target.student_id} #{target.name}　卒業予定 #{target.graduation_year} 年度（#{target.deadline.to_date} から）" \
           "　#{target.keep ? '残す' : '残さない（匿名にする）'}　#{circles}"
    end
    return if result.dry_run

    puts "消した人：#{result.deleted.size} 人、失敗：#{result.failures.size} 件"
    puts "部長・副部長がいなくなったサークル：#{Circle.where(id: result.circles_without_admin).pluck(:name).join('・')}" if result.circles_without_admin.any?
  end

  def print_retention(result)
    heading(result)
    puts "保存期限：#{result.retention_years} 年（#{result.cutoff.strftime('%Y-%m-%d %H:%M')} より前に最後の版ができたもの）"
    puts "書類：#{result.documents.size} 件"
    result.documents.each do |target|
      puts "  #{target.last_activity_at.to_date} #{target.circle_name}　#{target.kind}　#{target.confirmed ? '確定ずみ' : '下書き'}"
    end
    puts "行事（書類が残らないもの）：#{result.events} 件"
    puts "操作の記録：#{result.audit_logs} 件"
    puts "消した数：#{result.deleted}、失敗：#{result.failures.size} 件" unless result.dry_run
  end
end
