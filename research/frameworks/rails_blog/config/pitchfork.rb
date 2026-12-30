# Pitchfork (Shopify): single-threaded workers forked from a "mold" that is re-created from a warmed worker.
worker_processes Integer(ENV.fetch("WEB_CONCURRENCY", 8))
listen "[::]:3000"
timeout 30
refork_after [50, 100, 1000] unless ENV["PITCHFORK_REFORK"] == "0"

after_mold_fork do |_server, _mold|
  Process.warmup
end
