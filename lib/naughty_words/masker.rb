# frozen_string_literal: true

module NaughtyWords
  # String masking for `Base.filter`. Knows nothing about config or word lists.
  module Masker
    module_function

    # Masks `ranges` of `string`, longest first. A range overlapping one already
    # masked is skipped, so a longer word wins over a shorter one inside it.
    def mask(string, ranges, replacement)
      chars = string.chars
      masked = Array.new(chars.length, false)
      ranges.uniq.sort_by { |range| [-range.size, range.begin] }.each do |range|
        next if masked[range].any?

        masked.fill(true, range)
        range.each_with_index { |at, index| chars[at] = replacement[index % replacement.length] }
      end
      result = chars.join
      # `join` picks its own encoding when everything is ASCII; keep the input's.
      result.ascii_only? ? result.force_encoding(string.encoding) : result
    end
  end
end
