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
def str_to_bits(text)
  text.tr("GTCAgtca", "\x00\x01\x02\x03\x00\x01\x02\x03").each_byte.inject(0) { |bits, b| bits * 4 + b }
end
