# ZJIT compile output for one call site of each form. Run with
#   --zjit --zjit-call-threshold=2 --zjit-dump-hir  (or --zjit-perf, or --zjit-stats)
# Each loop body is its own "block in <main>" function; the line number names the form.
a = [1, 2, 3]
5.times { a.sum }                  # line 5: blockless sum
5.times { a.sum { |x| x } }        # line 6: sum with a block
5.times { a.count }                # line 7: blockless count
5.times { a.count { |x| x > 1 } }  # line 8: count with a block
5.times { a.sum(0) }               # line 9: sum(init)
5.times { a.count(2) }             # line 10: count(obj)
