# frozen_string_literal: true

require_relative "normalizer"

module NaughtyWords
  # One reading of a string: as written (level false), or normalized. Finds
  # words in that reading and reports where they are in the original string.
  class View
    # `word` as it is listed, and where it occurs in the original string.
    Match = Struct.new(:word, :range)

    # Every level also includes the ones before it, so normalizing can only add
    # matches. On its own it could lose some: "fuck\u2122" folds to "fuckTM",
    # which no longer ends at a word boundary.
    def self.all(string, level)
      levels = [false, :basic, :aggressive]
      levels.first(levels.index(level) + 1).map { |each_level| new(string, each_level) }
    end

    # `matches` without those lying entirely inside one of `shields`.
    def self.unshielded(matches, shields)
      # The furthest any shield starting at or before each position reaches.
      # Avoids comparing every match with every shield on long input.
      furthest = 0
      reach = shields.map(&:range).sort_by(&:begin).map do |shield|
        [shield.begin, furthest = [furthest, shield.end].max]
      end

      matches.reject do |match|
        range = match.range
        after = reach.bsearch_index { |start, _| start > range.begin } || reach.length
        after.positive? && reach[after - 1].last >= range.end
      end
    end

    # Compiled patterns are reused between calls; building them costs far more
    # than matching. Emptied when full so changing word lists cannot grow it
    # without limit.
    PATTERN_CACHE_LIMIT = 10_000

    def self.pattern(key)
      @patterns ||= {}
      @patterns.fetch(key) do
        @patterns = {} if @patterns.size >= PATTERN_CACHE_LIMIT
        @patterns[key] = yield
      end
    end

    def initialize(string, level)
      @level = level
      @text = string
      @text, @spans = Normalizer.fold(string, confusables: level == :aggressive) if fold?(string)
    rescue EncodingError
      # Binary or otherwise unconvertible: read it as written.
      @level = false
    end

    # Every occurrence of one of `words`, overlaps included. With
    # `word_boundaries`, only words not touching another letter or digit.
    def matches(words, word_boundaries: false)
      words.reject(&:empty?).flat_map do |word|
        pattern = pattern_for(word, word_boundaries)
        found = []
        position = 0
        while (match = pattern.match(@text, position))
          found << Match.new(word, original_range(match)) if real_match?(match)
          position = match.begin(0) + 1
        end
        found
      end
    end

    private

    def fold?(string)
      @level && !string.ascii_only?
    end

    def pattern_for(word, word_boundaries)
      View.pattern([word, @level, word_boundaries]) { build_pattern(word, word_boundaries) }
    end

    def build_pattern(word, word_boundaries)
      word = Normalizer.fold_word(word) if @level
      source = @level == :aggressive ? Normalizer.disguised_source(word) : Regexp.escape(word)
      source = "(?<![a-zA-Z0-9])#{source}(?![a-zA-Z0-9])" if word_boundaries
      Regexp.new(source, Regexp::IGNORECASE)
    end

    # Leetspeak alone would read plain numbers such as "455" as words.
    def real_match?(match)
      @level != :aggressive || match[0].match?(/\p{L}/) || !match[0].match?(/\p{N}/)
    end

    def original_range(match)
      return match.begin(0)...match.end(0) unless @spans

      @spans[match.begin(0)].first...@spans[match.end(0) - 1].last
    end
  end
end
