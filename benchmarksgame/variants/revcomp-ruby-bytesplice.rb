# The Computer Language Benchmarks Game
# https://salsa.debian.org/benchmarksgame-team/benchmarksgame/
#
# Based on revcomp-ruby-4.rb (contributed by Aaron Tavistock): one forked worker
# per sequence, each deleting the newlines, reversing and complementing with
# String#delete!, #reverse! and #tr!. Three changes, each toward what
# revcomp-python3-5.py (Jeremy Zerfas) already does:
#
# - stdin is read in binary mode, so the C string functions see bytes and skip
#   the UTF-8 character-boundary scan; Python reads bytes;
# - the output is wrapped at 60 by copying each line into a buffer that already
#   holds the newlines, with String#bytesplice (Ruby 3.3+), instead of
#   allocating a substring per line (1.7 million lines per 100 MB);
# - each worker writes its sequence to stdout itself, in input order, instead of
#   sending it back to the parent through a pipe for the parent to print. The
#   order is kept by a pipe per worker that closes when the worker is done
#   (Python: a Condition and a shared counter).

LINE = 60
FROM = "wsatugcyrkmbdhvnATUGCYRKMBDHVN"
TO   = "WSTAACGRYMKVHDBNTAACGRYMKVHDBN"

def reverse_complement(segment)
  header, _, sequence = segment.partition("\n")
  sequence.delete!("\n\r >")
  sequence.reverse!
  sequence.tr!(FROM, TO)

  length = sequence.bytesize
  out = "\n".b * (length + (length + LINE - 1) / LINE)
  src = 0
  dst = 0
  while src < length
    n = length - src < LINE ? length - src : LINE
    out.bytesplice(dst, n, sequence, src, n)
    src += LINE
    dst += LINE + 1
  end
  [">#{header}\n", out]
end

STDIN.binmode
STDOUT.binmode
previous_done = nil
pids = []
STDIN.each_line(">") do |segment|
  next if segment.bytesize < 2
  done_reader, done_writer = IO.pipe
  wait_for = previous_done
  pids << Process.fork do
    done_reader.close
    header, body = reverse_complement(segment)
    wait_for&.read # returns at EOF, when the previous worker has written and exited
    STDOUT.write(header, body)
    STDOUT.flush
  end
  done_writer.close
  previous_done&.close
  previous_done = done_reader
end
pids.each { |pid| Process.wait(pid) }
