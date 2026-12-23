# Semantics/encoding differential for String#gsub / #gsub!. Prints one line per case:
# result (bytes, encoding, ascii_only?, valid_encoding?, frozen?) and the full state of $~
# afterwards (string, frozen?, regexp, every group's byte offsets, pre/post match), or the
# exception. Run under two rubies and diff the outputs.
#   ruby gsub_diff.rb > a.txt 2>&1 ; other/ruby gsub_diff.rb > b.txt 2>&1 ; diff a.txt b.txt
# The patch prints one fewer "historical binary regexp match" warning per gsub call (no closing
# re-search); strip those before diffing:
#   sed -E 's/gsub_diff\.rb:[0-9]+: warning: historical binary regexp match \/\.\.\.\/n against [A-Z0-9-]+ string//' a.txt | grep -v '^$'
def show_md(m)
  return "nil" unless m
  groups = (0...m.size).map { |i| m.byteoffset(i) }
  [m.string, m.string.encoding, m.string.frozen?, m.regexp, groups, m.to_a, m.pre_match, m.post_match,
   (m.names.empty? ? nil : m.named_captures)].inspect
end

def show_str(s)
  [s.b, s.encoding, s.ascii_only?, s.valid_encoding?, s.frozen?].inspect
end

RECEIVERS = [
  "", "a", "abc", "a1b22c333", "hello world foo", "**bold** and **more**", "<p>x</p><b>y</b>",
  "café 1 naïve 22", "あいう 1 え", "a1b2".encode("UTF-16LE"),
  "a1b2\xff".b, "a1b2\xff".dup.force_encoding("UTF-8"), "a1\xa4\xa2b2".dup.force_encoding("EUC-JP"),
  "a1b2".encode("US-ASCII"), "x" * 40 + "1", "1\n2\n3", "aaa",
]
PATTERNS = [
  /\d/, /(\d+)/, /(?<n>\d)(?<m>[a-z])?/, /\*\*(.+?)\*\*/, /<[^>]+>/, //, /(?=\d)/, /\b/, /$/,
  /(a)|(b)/, /[^a-z0-9]+/, /é/, /(.)/, /\d/n, /(\d)(z)?/, /\z/, /\A/, /x*/,
]
TEMPLATES = [
  "", "X", '<\1>', '<\0>', '\\\\', '\`|\\\'', '[\2](\1)', '\k<n>', '\&\&', '\9', '\\',
  "é\\1", "<\xff\\1>".b, '<\1>'.encode("US-ASCII"), "あ", '\1'.encode("UTF-16LE"),
  '\+', 'a\\', "<\\1>".dup.force_encoding("EUC-JP"),
]
HASHES = [{ "1" => "one", "2" => "two" }, Hash.new("D").merge("1" => "uno")]

def run(label)
  "zz" =~ /(z)(q)?(z)?/   # a $~ that gsub may or may not reuse
  r = begin
    show_str(yield)
  rescue => e
    "#{e.class}: #{e.message}"
  end
  puts "#{label} => #{r} ; $~=#{show_md($~)}"
end

RECEIVERS.each_with_index do |s, si|
  PATTERNS.each_with_index do |pat, pi|
    TEMPLATES.each_with_index do |t, ti|
      run("gsub s#{si} p#{pi} t#{ti}") { s.gsub(pat, t) }
      run("gsub! s#{si} p#{pi} t#{ti}") { x = s.dup; r = x.gsub!(pat, t); [x, r.nil?].inspect }
      run("sub s#{si} p#{pi} t#{ti}") { s.sub(pat, t) }
    end
    HASHES.each_with_index do |h, hi|
      run("gsub-hash s#{si} p#{pi} h#{hi}") { s.gsub(pat, h) }
    end
    run("gsub-block s#{si} p#{pi}") { s.gsub(pat) { "[#{$~ && $~.offset(0).inspect}|#{$1}]" } }
    run("gsub-str-pat s#{si} p#{pi}") { s.gsub("1", '<\0>') }
  end
end

# $~ as seen from a frozen receiver, a shared substring and a receiver changed afterwards
s = +"a1b2c3"
run("mutate-after") { r = s.gsub(/(\d)/, '<\1>'); s << "zz"; r }
run("frozen") { "a1b2".freeze.gsub(/(\d)/, '<\1>') }
run("substr") { ("q" * 30 + "a1b2")[30..].gsub(/(\d)/, '<\1>') }
# A MatchData already handed out must not change
"x9" =~ /(\d)/; held = $~
run("busy") { "a1b2".gsub(/(\d)/, "X") }
puts "held => #{show_md(held)}"
# Exception paths: master leaves $~ at the last match before the raise, the patch leaves it
# as it was before the call. Both must be consistent; print only consistency.
[["<\\1>"], ["X"], [""]].each do |(t)|
  re = Regexp.new('(a)|(x+x+)+y\2', timeout: 0.02)
  "zz" =~ /(z)(q)?(z)?/
  begin
    ("aaa" + "x" * 40 + "!").gsub(re, t)
  rescue Regexp::TimeoutError
  end
  m = $~
  ok = (0...m.size).all? { |i| b, e = m.byteoffset(i); b.nil? || (e <= m.string.bytesize && m.string.byteslice(b...e) == m[i]) }
  puts "timeout #{t.inspect} consistent=#{ok}"
end
