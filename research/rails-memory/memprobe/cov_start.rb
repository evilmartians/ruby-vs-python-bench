# Loaded with RUBYOPT=-r/data/fw/memprobe/cov_start.rb before probe.rb: counts method calls in every file loaded after it.
require "coverage"
Coverage.start(methods: true)
