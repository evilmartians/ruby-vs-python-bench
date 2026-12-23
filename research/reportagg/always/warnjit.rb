def f(a) = a.count(1) {}   # line 1
$VERBOSE = nil
1000.times { f([1, 2]) }
$stderr = STDOUT
$VERBOSE = true
f([1, 2])
def g(a) = [a].each { |x| x.count(1) {} }   # line 7: count called from a block inside Array#each
1000.times { $VERBOSE = nil; g([1]) }
$VERBOSE = true
g([1])
