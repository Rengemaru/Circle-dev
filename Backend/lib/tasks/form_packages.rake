# 書類のまとまり（form_packages/）の命令。
#   bin/rails form_packages:check        … 中身を検査する。エラーが1つでもあれば失敗で終わる
#   bin/rails form_packages:fingerprint  … 新しい版の指紋を fingerprints.yml に書き足す（控えた指紋は変えない）
#   bin/rails "form_packages:sample[event_application,v3]"            … sample.json で試し刷りの PDF を作る（tmp/form_pdf/ に出る）
#   bin/rails "form_packages:grid[event_application,v3,sankanegai_meibo]" … 背景に方眼と配置データの枠を重ねた PDF（座標を調べる道具）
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

  desc "sample.json で試し刷りの PDF を作る（tmp/form_pdf/<種類>_<版>.pdf）"
  task :sample, %i[kind version] => :environment do |_, args|
    kind = args.fetch(:kind)
    version = args[:version] || FormPdf::Builder.latest_version(kind)
    data = JSON.parse(File.read(FormPdf::Builder.default_root.join(kind, version, "sample.json")))
    builder = FormPdf::Builder.new(kind:, version:, data:)
    path = Rails.root.join("tmp/form_pdf/#{kind}_#{version}.pdf")
    FileUtils.mkdir_p(path.dirname)
    File.binwrite(path, builder.render)
    puts "作りました: #{path.relative_path_from(Rails.root)}（#{builder.template_names.join('、')}）"
  rescue FormPdf::ContentError => e
    e.problems.each { |problem| puts problem }
    abort "PDF にできない値があります"
  end

  desc "背景に 10pt の方眼と配置データの枠を重ねた PDF を作る（tmp/form_pdf/<種類>_<版>_<様式>_grid.pdf）"
  task :grid, %i[kind version template] => :environment do |_, args|
    dir = FormPdf::Builder.default_root.join(args.fetch(:kind), args.fetch(:version), "templates")
    name = args.fetch(:template)
    overlay = FormPdf::Overlay.new(background: File.binread(dir.join("#{name}.pdf")), layout: JSON.parse(File.read(dir.join("#{name}.json"))),
                                   font_path: Rails.application.config.x.form_pdf_font)
    path = Rails.root.join("tmp/form_pdf/#{args[:kind]}_#{args[:version]}_#{name}_grid.pdf")
    FileUtils.mkdir_p(path.dirname)
    File.binwrite(path, overlay.grid)
    puts "作りました: #{path.relative_path_from(Rails.root)}"
  end
end
