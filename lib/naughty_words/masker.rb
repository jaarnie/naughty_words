# frozen_string_literal: true

module NaughtyWords
  # Word matching and masking for `Base`. Knows nothing about config or word lists.
  module Masker
    module_function

    # Every range of `string` where one of `words` occurs, overlaps included.
    # With `word_boundaries`, only words not touching another letter or digit.
    def ranges(string, words, word_boundaries: false)
      words.reject(&:empty?).flat_map do |word|
        pattern = /#{Regexp.escape(word)}/i
        pattern = /(?<![a-zA-Z0-9])#{pattern}(?![a-zA-Z0-9])/ if word_boundaries
        ranges = []
        position = 0
        while (match = pattern.match(string, position))
          ranges << (match.begin(0)...match.end(0))
          position = match.begin(0) + 1
        end
        ranges
      end
    end

    def shielded?(range, shields)
      shields.any? { |shield| shield.cover?(range) }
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
        next text if shielded?(match.begin(0)...match.end(0), shields)

        (replacement * text.length)[0, text.length]
      end
    end
  end
end
