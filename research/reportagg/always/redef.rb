class Integer
  alias_method :orig_plus, :+
  def +(o) = (o == 1 ? orig_plus(o).orig_plus(100) : orig_plus(o))
end
p [[1, 1].sum, [1, 1].sum { _1 }, [1, 1].sum(0) { _1 }]
