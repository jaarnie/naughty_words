# frozen_string_literal: true

module NaughtyWords
  # String masking for `Base.filter`. Knows nothing about config or word lists.
  module Masker
    GRAWLIX = "@#$%&!"

    STRATEGIES = {
      redacted: ->(_word) { "[redacted]" },
      first_letter: ->(word) { word[0] + ("*" * (word.length - 1)) },
      grawlix: ->(word) { fit(GRAWLIX, word.length) }
    }.freeze

    module_function

    # What to put in place of a denied word: a named or custom `strategy`, else
    # `replacement`, repeated or cut to the length of the word.
    def replacer(strategy, replacement)
      return ->(word) { fit(replacement, word.length) } if strategy.nil?
      return strategy if strategy.respond_to?(:call)

      STRATEGIES.fetch(strategy) do
        raise ArgumentError, "Invalid strategy #{strategy.inspect}. " \
                             "Must respond to call or be one of: #{STRATEGIES.keys.join(", ")}"
      end
    end

    def fit(text, length)
      (text * ((length / text.length) + 1))[0, length]
    end

    # Replaces each of `ranges` in `string` with what the block returns for the
    # text there. The result is inserted as is, never as a regexp template.
    def replace(string, ranges)
      chars = string.chars
      position = 0
      parts = longest(ranges, chars.length).sort_by(&:begin).flat_map do |range|
        before = chars[position...range.begin]
        position = range.end
        before << yield(chars[range].join).to_s
      end
      result = (parts + chars[position..]).join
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
