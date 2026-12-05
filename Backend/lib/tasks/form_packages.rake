# 書類のまとまり（form_packages/）の命令。
#   bin/rails form_packages:check        … 中身を検査する。エラーが1つでもあれば失敗で終わる
#   bin/rails form_packages:fingerprint  … 新しい版の指紋を fingerprints.yml に書き足す（控えた指紋は変えない）
namespace :form_packages do
  desc "書類のまとまり（form_packages/）の中身を検査する"
  task check: :environment do
    result = FormPackages::Checker.new.run
    result.problems.each { |problem| puts problem }
    puts "エラー #{result.errors.size} 件、注意 #{result.warnings.size} 件"
    abort "検査に落ちました。エラーを直してください。" unless result.ok?
  end

  desc "新しい版の指紋を form_packages/fingerprints.yml に書き足す"
  task fingerprint: :environment do
    root = FormPackages::Checker.default_root
    added = FormPackages::Fingerprint.record_missing(root, root.join("fingerprints.yml"))
    if added.empty?
      puts "書き足す版はありません（控えた指紋は変えません）"
    else
      added.each_key { |name| puts "控えました: #{name}" }
    end
  end
end
