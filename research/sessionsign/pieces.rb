# Usage: ruby pieces.rb PIECE 1 N. Splits Base64 urlsafe encode/decode and the
# string steps of SessionSign into their primitive calls, for instruction counts.
require_relative "../../web/ruby/workloads"
piece, n = ARGV[0], Integer(ARGV[2])
sessions = Workloads::SessionSign.new.instance_variable_get(:@sessions)
jsons = sessions.map { JSON.generate(_1) }
packed = jsons.map { [_1].pack("m0") }
datas = jsons.map { Base64.urlsafe_encode64(_1, padding: false) }
padded = datas.map { _1.ljust((_1.length + 3) & ~3, "=").tr("-_", "+/") }
sigs = datas.map { OpenSSL::HMAC.hexdigest("SHA256", Workloads::SessionSign::SECRET, _1) }
cookies = datas.zip(sigs).map { |d, s| "#{d}--#{s}" }
values = cookies.map { _1.split("--", 2)[0] }
acc = 0
body = case piece
  when "loop" then -> i { acc += i }
  when "pack_m0" then -> i { [jsons[i]].pack("m0") }
  when "pack_m0_tr" then -> i { s = [jsons[i]].pack("m0"); s.tr!("+/", "-_"); s }
  when "pack_m0_chomp_tr" then -> i { s = [jsons[i]].pack("m0"); s.chomp!("==") or s.chomp!("="); s.tr!("+/", "-_"); s }
  when "urlsafe_encode64" then -> i { Base64.urlsafe_encode64(jsons[i], padding: false) }
  when "unpack1_m0" then -> i { padded[i].unpack1("m0") }
  when "decode_prep" then -> i { s = values[i]; !s.end_with?("=") && s.length % 4 != 0 ? s.ljust((s.length + 3) & ~3, "=").tr!("-_", "+/") : s.tr("-_", "+/") }
  when "urlsafe_decode64_value" then -> i { Base64.urlsafe_decode64(values[i]) }
  when "urlsafe_decode64_data" then -> i { Base64.urlsafe_decode64(datas[i]) }
  when "interp" then -> i { "#{datas[i]}--#{sigs[i]}" }
  when "plus" then -> i { datas[i] + "--" + sigs[i] }
  when "split" then -> i { cookies[i].split("--", 2) }
  when "partition" then -> i { cookies[i].partition("--") }
  else abort piece
end
n.times { 500.times(&body) }
