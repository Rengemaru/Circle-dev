# 1つの物（クラスや物）のメソッドを、ブロックの間だけ差し替える（minitest 6 には minitest/mock がないため。gem は足さない）。
# 例：swap_method(Cleanup::Anonymizer, :new, ->(user) { ... }) { ... }
module MethodSwap
  def swap_method(object, name, replacement)
    own = object.singleton_methods(false).include?(name) ? object.method(name) : nil
    object.define_singleton_method(name, &replacement)
    yield
  ensure
    object.singleton_class.remove_method(name)
    object.define_singleton_method(name, own) if own
  end
end
