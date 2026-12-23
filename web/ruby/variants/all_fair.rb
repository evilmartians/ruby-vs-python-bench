# frozen_string_literal: true
# Loads the variants that need no Python counterpart, one per workload, so a
# single config can run "the best idiomatic Ruby" across the web suite:
#   ruby --zjit -r web/ruby/variants/all_fair.rb web/ruby/harness.rb NAME ITER INNER
# Workloads not listed keep the workloads.rb version. The borderline variants
# (session_sign_hmac_template, report_aggregate_data, report_aggregate_topn,
# text_processing_tr_s) are left out on purpose; see research/workloads.md.
require_relative "router_find"
require_relative "request_parse_qsl"  # request_parse_cgi kept empty pairs and skipped U+FFFD replacement
require_relative "report_aggregate_loops"
require_relative "text_processing_strip"
