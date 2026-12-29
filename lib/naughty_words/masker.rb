# frozen_string_literal: true

module NaughtyWords
  # String masking for `Base.filter`. Knows nothing about config or word lists.
  module Masker
    module_function

    # Masks `ranges` of `string` with `replacement`, repeated or cut to fit.
    def mask(string, ranges, replacement)
      chars = string.chars
      longest(ranges, chars.length).each do |range|
        range.each_with_index { |at, index| chars[at] = replacement[index % replacement.length] }
      end
      result = chars.join
      # `join` picks its own encoding when everything is ASCII; keep the input's.
      result.ascii_only? ? result.force_encoding(string.encoding) : result
    end

    # `ranges` without those overlapping a longer one, so a longer word wins over
    # a shorter one inside it. `length` is that of the string they refer to.
    def longest(ranges, length)
      taken = Array.new(length, false)
      ranges.uniq.sort_by { |range| [-range.size, range.begin] }.select do |range|
        next false if taken[range].any?

        taken.fill(true, range)
        true
      end
    end
  end
end
