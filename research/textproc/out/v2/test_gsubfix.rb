# frozen_string_literal: false
require 'test/unit'
class TestGsubFix < Test::Unit::TestCase
  def S(*a) String.new(*a) end
  def test_gsub_last_match
    s = S("a1b22c333")
    assert_equal(S("aXbXcX"), s.gsub(/(\d+)/, S("X")))
    assert_equal(["333", "333"], $~.to_a)
    assert_equal("a1b22c", $~.pre_match)
    assert_equal([6, 9], $~.offset(0))
    assert_equal(s, $~.string)
    assert_predicate($~.string, :frozen?)

    assert_equal(S("a<1>b<22>c<333>"), s.gsub(/(\d+)/, S('<\1>')))
    assert_equal("333", $1)
    assert_equal(/(\d+)/, $~.regexp)

    assert_equal(S("a1b22c333"), s.gsub(/z/, S("x")))
    assert_nil($~)

    assert_equal(S("<a>1<b>22<c>333"), s.gsub(/[a-z]/, "a" => "<a>", "b" => "<b>", "c" => "<c>"))
    assert_equal("c", $~[0])

    t = S("a1b2")
    t.gsub!(/(\d)/, S('<\1>'))
    assert_equal(S("a<1>b<2>"), t)
    assert_equal("a1b2", $~.string)
    assert_equal("2", $1)

    "x9" =~ /(\d)/
    m = $~
    assert_equal(S("aXbX"), S("a1b2").gsub(/(\d)/, S("X")))
    assert_equal("9", m[1], "a MatchData already handed out is not reused")
    assert_equal("2", $1)
  end

  # An exception raised by a search inside gsub must not leave $~ half
  # updated: the registers of a match in the receiver with the string of an
  # older match.
  def test_gsub_last_match_after_timeout
    re = Regexp.new('(a)|(x+x+)+y\\2', timeout: 0.05)
    s = S("aaa" + "x" * 40 + "!")
    [S('<\\1>'), S("X"), S("")].each do |repl|
      "zz" =~ /(z)(q)?(z)?/
      assert_raise(Regexp::TimeoutError) { s.gsub(re, repl) }
      m = $~
      assert_include([S("zz"), s], m.string, repl.inspect)
      m.size.times do |i|
        b, e = m.byteoffset(i)
        next unless b
        assert_operator(e, :<=, m.string.bytesize, "group #{i} for #{repl.inspect}")
        assert_equal(m.string.byteslice(b...e), m[i], "group #{i} for #{repl.inspect}")
      end
    end
  end

  # While gsub is searching, ObjectSpace ([Bug #19159]) must not show a
  # MatchData whose registers point into the receiver while its string is
  # another one.
  def test_gsub_incomplete_match_not_visible
    re = Regexp.new('(a)|(x+x+)+y\\2', timeout: 0.5)
    s = S("aaa" + "x" * 40 + "!")
    "zz" =~ /(z)(q)?(z)?/
    running = false
    stop = false
    scans = 0
    bad = []
    th = Thread.new do
      Thread.pass until running || stop
      until stop
        ObjectSpace.each_object(MatchData) do |md|
          bad << [:object_space, md.string] if md.regexp.equal?(re) && md.string != s
        end
        scans += 1 if running
        Thread.pass
      end
    end
    running = true
    begin
      s.gsub(re, S('<\\1>'))
    rescue Regexp::TimeoutError
    end
    running = false
    stop = true
    th.join
    omit "no thread switch happened during the search" if scans == 0
    assert_equal([], bad.uniq)
  end

  # A lambda called from threads started in another method shares one $~
  # ([Bug #17507]), so gsub must not work in the MatchData it finds there:
  # another thread would read it half updated.
  def test_gsub_incomplete_match_not_shared_through_lambda
    re = Regexp.new('(a)|(x+x+)+y\\2', timeout: 0.5)
    long = S("aaa" + "x" * 40 + "!")
    short = S("zbz")
    ready = started = done = false
    reads = 0
    bad = []
    worker = lambda do |role|
      if role == :searcher
        Thread.pass until ready
        started = true
        begin
          long.gsub(re, S('<\\1>'))
        rescue Regexp::TimeoutError
        end
        done = true
      else
        short.gsub(/(b)(q)?(z)?/, S("B")) # room for the registers of +re+
        ready = true
        Thread.pass until started
        until done
          # Master shares the other thread's matches here, which is fine as
          # long as each one is whole: its text must match its regexp.
          m = $~
          bad << [m.string, m[0]] if m && !(m[0] && m.regexp.match?(m[0]))
          reads += 1
          Thread.pass
        end
      end
    end
    # Threads started from another method, so the lambda's $~ is shared
    run_in_threads(worker, :searcher, :reader)
    omit "no thread switch happened during the search" if reads == 0
    assert_equal([], bad.uniq)
  end

  def run_in_threads(worker, *roles)
    roles.map { |role| Thread.new { worker.(role) } }.each(&:join)
  end

  def test_gsub_template_pieces
    assert_equal(S("a<a|b2c>b<a1b|c>c"), S("a1b2c").gsub(/\d/, S('<\`|\\\'>')))
    assert_equal(S("a[1](a)b[2](a1b)c"), S("a1b2c").gsub(/\d/, S('[\0](\`)')))
    assert_equal(S("a\\1b"), S("a1b").gsub(/(\d)/, S('\\\\\1')))
    assert_equal(S("ax\u{e9}yb"), S("a1b").gsub(/(\d)/, S("x\u{e9}y")))
    assert_equal(S("a<\u{e9}>b"), S("a\u{e9}b").gsub(/(\u{e9})/, S('<\1>')))
    r = S("a1b").gsub(/(\d)/, S('<\1>').encode(Encoding::US_ASCII))
    assert_equal(Encoding::UTF_8, r.encoding)
    assert_predicate(r, :ascii_only?)
    r = S("a1b").gsub(/(\d)/, S("<\u{e9}\\1>"))
    assert_equal(S("a<\u{e9}1>b"), r)
    assert_not_predicate(r, :ascii_only?)
    assert_predicate(r, :valid_encoding?)
    r = S("a1b".b).gsub(/(\d)/n, S("<\xff\\1>".b))
    assert_equal(S("a<\xff1>b".b), r)
    assert_equal(Encoding::BINARY, r.encoding)
    assert_raise(Encoding::CompatibilityError) do
      S("\u{e9}1").gsub(/(\d)/, S("<\xff\\1>".b))
    end
    assert_equal(S("a<1>b<2>"), S("a1b2").gsub(/(?<d>\d)/, S('<\k<d>>')))
    assert_equal(S("ab"), S("a1b2").gsub(/\d/, S("")))
    assert_predicate(S("a1b2").gsub(/\d/, S("")), :ascii_only?)
  end

end
