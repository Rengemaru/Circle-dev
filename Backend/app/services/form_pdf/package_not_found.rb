module FormPdf
  # 書類の種類か版が見つからない（form_packages/<種類>/<版> がない、名前の形が違う）
  class PackageNotFound < ArgumentError; end
end
