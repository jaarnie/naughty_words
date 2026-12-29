# frozen_string_literal: true

module NaughtyWords
  # String masking for `Base.filter`. Knows nothing about config or word lists.
  module Masker
    module_function

    # Every range of `string` where one of `words` occurs, overlaps included.
    def ranges(string, words)
      words.reject(&:empty?).flat_map do |word|
        pattern = /#{Regexp.escape(word)}/i
        ranges = []
        position = 0
        while (match = pattern.match(string, position))
          ranges << (match.begin(0)...match.end(0))
          position = match.begin(0) + 1
        end
        ranges
      end
    end

    # Masks each occurrence of `word` unless it lies entirely inside one of the
    # `shields`. A partial overlap is still masked, so a denied word cannot
    # hide by running into an allowed one.
    def mask!(result, word, replacement, shields)
      # Block form: the return value is used verbatim. The two-argument form
      # treats the replacement as a template, so a replacement containing
      # "\\0" or "\\" would expand backreferences instead of masking.
      result.gsub!(/#{Regexp.escape(word)}/i) do |text|
        match = Regexp.last_match
        next text if shields.any? { |range| range.cover?(match.begin(0)...match.end(0)) }

        (replacement * text.length)[0, text.length]
      end
    end
  end
end
