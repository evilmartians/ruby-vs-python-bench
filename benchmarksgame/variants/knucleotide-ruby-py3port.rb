# The Computer Language Benchmarks Game
# https://salsa.debian.org/benchmarksgame-team/benchmarksgame/
#
# Ruby port of knucleotide-python3-3.py (submitted by Joerg Baumann), the program
# the Python side of this suite runs. Same algorithm, step for step:
# - the sequence is translated to the bytes 0..3 (GTCA) and split into one
#   partition per core, each counted in a forked worker (Python: a fork Pool);
# - frame 1 is counted by deleting one nucleotide at a time and measuring how
#   much shorter the string got (Python: bytes.translate(None, n));
# - frame 2 is counted with substring counts plus the same replace trick for the
#   overlapping pairs GG, AA, TT, CC;
# - frames 3, 4, 6, 12 and 18 are counted in one pass with a rolling 2-bit
#   integer key, one hashtable per frame, longest frame masked down to the rest;
# - workers send back only the counts that are printed.
#
# Python's bytes.count(sub) has no Ruby builtin; count_substr does it with
# String#gsub(sub, "") and the length difference, a single C pass that is the
# same replace-and-measure step the Python program uses for the overlaps.

require "etc"

def count_substr(str, sub)
  (str.bytesize - str.gsub(sub, "").bytesize) / sub.bytesize
end

def count_frequencies(sequence, reading_frames, i, j)
  frames = reading_frames.map(&:first).sort.reverse
  frequences_mask_list = frames.map { |frame| [Hash.new(0), (1 << (2 * frame)) - 1] }
  frame = frames[0]
  frequences, mask = frequences_mask_list[0]
  short_frame_frequences = frequences_mask_list[1..]

  mono_nucleotides = []
  frame_tail = frames.size - 1
  if frame_tail >= 0 && frames[frame_tail] == 1
    freq = frequences_mask_list[frame_tail][0]
    worklist = sequence.byteslice(i, j - i)
    len_before = worklist.bytesize
    while len_before > 0
      n = worklist.byteslice(0, 1)
      worklist = worklist.delete(n)
      len_after = worklist.bytesize
      freq[n.ord] = len_before - len_after
      len_before = len_after
      mono_nucleotides << n
    end
    frame_tail -= 1
  end

  if frame_tail >= 0 && frames[frame_tail] == 2 && !mono_nucleotides.empty?
    freq = frequences_mask_list[frame_tail][0]
    worklist = sequence.byteslice(i, [j + 1, sequence.bytesize].min - i)
    overlaps = []
    mono_nucleotides.product(mono_nucleotides).each do |n, m|
      v = n + m
      bits = n.ord * 4 + m.ord
      freq[bits] = count_substr(worklist, v)
      overlaps << [v, bits, n + v] if n == m
    end
    overlaps.each do |v, bits, pattern|
      count = worklist.bytesize
      tmp = worklist.gsub(pattern + pattern, "12")
      tmp = tmp.gsub(pattern, "1")
      count = (count - tmp.bytesize) / 2
      count += count_substr(tmp, "1" + v)
      count += count_substr(tmp, "2" + v[0])
      freq[bits] += count
    end
    frame_tail -= 1
  end

  short_frame_frequences = short_frame_frequences[0, frame_tail]
  unless short_frame_frequences.empty?
    bits = 0
    if i == 0
      k = i
      while k < i + frame - 1
        bits = bits * 4 + sequence.getbyte(k)
        short_frame_frequences.each_with_index do |(f, m), t|
          f[bits & m] += 1 if k - i + 1 >= frames[t + 1]
        end
        k += 1
      end
    else
      k = i - frame + 1
      while k < i
        bits = bits * 4 + sequence.getbyte(k)
        k += 1
      end
    end

    while k < j
      bits = (bits * 4 + sequence.getbyte(k)) & mask
      frequences[bits] += 1
      short_frame_frequences.each { |f, m| f[bits & m] += 1 }
      k += 1
    end
  end

  frames.each_with_index.map do |fr, idx|
    [fr, sequence.bytesize - fr + 1, frequences_mask_list[idx][0]]
  end
end

# Only the counts that are printed go back to the parent (Python's lean_call).
def lean(results, reading_frames)
  results.map do |frame, n, frequences|
    wanted = reading_frames.select { |f, _| f == frame }.flat_map(&:last)
    [frame, n, wanted.to_h { |bits| [bits, frequences[bits]] }]
  end
end

def read_sequence(io, header)
  io.each_line { |line| break if line.start_with?(">") && line[1, header.size] == header }
  sequence = String.new(encoding: Encoding::BINARY)
  io.each_line do |line|
    break if line.start_with?(">")
    sequence << line
  end
  sequence.delete!("\n\r\t ")
  sequence.tr!("GTCAgtca", "\x00\x01\x02\x03\x00\x01\x02\x03")
  sequence
end

def lookup_frequency(results, frame, bits)
  n = 1
  frequency = 0
  results.each do |fr, nn, frequencies|
    next unless fr == frame
    n = nn
    frequency += frequencies.fetch(bits, 0)
  end
  [frequency, n > 0 ? n : 1]
end

def display(out, results, display_list, sort: false, relative: false, last: false)
  lines = display_list.map { |k_nucleotide, frame, bits| [k_nucleotide, lookup_frequency(results, frame, bits)] }
  lines = lines.sort_by { |k_nucleotide, (frequency, _)| [-frequency, k_nucleotide] } if sort
  lines.each do |k_nucleotide, (frequency, n)|
    out << if relative
             format("%s %.3f\n", k_nucleotide, frequency * 100.0 / n)
           else
             "#{frequency}\t#{k_nucleotide}\n"
           end
  end
  out << "\n" unless last
end

def str_to_bits(text)
  text.tr("GTCAgtca", "\x00\x01\x02\x03\x00\x01\x02\x03").each_byte.inject(0) { |bits, b| bits * 4 + b }
end

STDIN.binmode
sequence = read_sequence(STDIN, "THREE")

mono_nucleotides = %w[G A T C]
di_nucleotides = mono_nucleotides.product(mono_nucleotides).map(&:join)
k_nucleotides = %w[GGT GGTA GGTATT GGTATTTTAATT GGTATTTTAATTTATAGT]

reading_frames = [
  [1, mono_nucleotides.map { |s| str_to_bits(s) }],
  [2, di_nucleotides.map { |s| str_to_bits(s) }]
] + k_nucleotides.map { |s| [s.size, [str_to_bits(s)]] }

cpus = Etc.nprocessors
n = sequence.bytesize > 128 * cpus ? cpus : 1
partitions = (0..n).map { |p| sequence.bytesize * p / n }

results =
  if n == 1
    lean(count_frequencies(sequence, reading_frames, 0, sequence.bytesize), reading_frames)
  else
    workers = (0...n).map do |p|
      reader, writer = IO.pipe
      pid = Process.fork do
        reader.close
        writer.write(Marshal.dump(lean(count_frequencies(sequence, reading_frames, partitions[p], partitions[p + 1]), reading_frames)))
        writer.close
      end
      writer.close
      [pid, reader]
    end
    workers.flat_map do |pid, reader|
      data = Marshal.load(reader.read)
      reader.close
      Process.wait(pid)
      data
    end
  end

display_list = ->(list) { list.map { |s| [s, s.size, str_to_bits(s)] } }
out = +""
display(out, results, display_list.(mono_nucleotides), relative: true, sort: true)
display(out, results, display_list.(di_nucleotides), relative: true, sort: true)
display(out, results, display_list.(k_nucleotides), last: true)
STDOUT.write(out)
