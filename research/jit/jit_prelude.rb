# frozen_string_literal: true
# Prototype of an upstream change, NOT workload code: Ruby definitions of block-taking
# core methods that CRuby still implements in C, the way array.rb already defines
# Array#each, #map, #select and #find under `with_jit`. A block called from a C method
# goes C -> VM -> JIT for every element and `break` unwinds through a C frame with
# setjmp/longjmp; a Ruby definition lets ZJIT/YJIT call (or inline) the block directly.
# Load with: ruby --zjit -r ./research/jit/jit_prelude.rb ...
# Semantics kept for the block forms used here; block-less calls go to the C originals.
class Array
  alias_method :__c_each_with_index, :each_with_index
  def each_with_index(*args, &blk)
    return __c_each_with_index(*args, &blk) unless blk && args.empty?
    i = 0
    while i < length
      yield self[i], i
      i += 1
    end
    self
  end

  alias_method :__c_count, :count
  def count(*args, &blk)
    return __c_count(*args, &blk) unless blk && args.empty?
    n = 0
    i = 0
    while i < length
      n += 1 if yield(self[i])
      i += 1
    end
    n
  end

  alias_method :__c_sum, :sum
  def sum(init = 0, &blk)
    return __c_sum(init, &blk) unless blk && init.is_a?(Integer)
    s = init
    i = 0
    while i < length
      s += yield(self[i])
      i += 1
    end
    s
  end

  alias_method :__c_group_by, :group_by
  def group_by(&blk)
    return __c_group_by(&blk) unless blk
    h = {}
    i = 0
    while i < length
      v = self[i]
      (h[yield(v)] ||= []) << v
      i += 1
    end
    h
  end
end
