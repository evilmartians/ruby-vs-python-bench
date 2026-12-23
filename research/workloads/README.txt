Scripts behind research/workloads.md. None of them is a measurement: they were run
while other agents loaded the machine, to choose between variants. Rerun on a quiet
machine before quoting anything.

ab.rb          interleaved best-of A/B of web variants and Python ('-', 'py', 'py:FILE')
prof.rb        stackprof of one web workload (its GC shares are unreliable on macOS)
selftime.py    self-time per function from macOS `sample` output
micro_re.*     Regexp#match vs =~ vs match? against Python fullmatch (Router routes)
micro_hmac.*   OpenSSL::HMAC call patterns against Python hmac
ra_stages.*    ReportAggregate stage by stage; sortk.rb: sort strategies for the top 20
tp_stages.*    TextProcessing stage by stage; gs.*: gsub forms vs re.sub; slug.rb: slugify forms
rc_stages.rb   reverse-complement steps on one 127 MB sequence; rc_wrap.rb: line-wrap strategies
kn_one.*       one k-nucleotide partition through the ported count_frequencies (kn_lib.rb)
