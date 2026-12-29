# frozen_string_literal: true

module NaughtyWords
  # Undoes common ways of disguising a word, while keeping track of where each
  # character came from so matches can be reported against the original string.
  module Normalizer
    # Zero-width space/joiners, word joiner, BOM and soft hyphen.
    INVISIBLE = /[\u200B-\u200D\u2060\uFEFF\u00AD]/

    # Cyrillic, Greek and other letters that look like a Latin one.
    CONFUSABLES = {
      "a" => "\u0430\u03B1", "c" => "\u0441", "d" => "\u0501", "e" => "\u0435\u03B5",
      "g" => "\u0261", "h" => "\u04BB\u043D", "i" => "\u0456\u03B9\u0131", "j" => "\u0458",
      "k" => "\u043A\u03BA", "m" => "\u043C", "n" => "\u0578", "o" => "\u043E\u03BF",
      "p" => "\u0440\u03C1", "s" => "\u0455", "t" => "\u0442\u03C4", "u" => "\u03C5\u03BC",
      "w" => "\u051D", "x" => "\u0445\u03C7", "y" => "\u0443"
    }.flat_map { |latin, lookalikes| lookalikes.chars.map { |char| [char, latin] } }.to_h.freeze

    LEET = {
      "a" => "4@", "e" => "3", "i" => "1!", "l" => "1|", "o" => "0", "s" => "5$", "t" => "7"
    }.freeze
    VOWELS = %w[a e i o u].freeze

    # What may sit between the letters of a spelled-out word ("f.u.c.k"). The
    # cap keeps matching time linear in the length of the string. Turning case
    # folding off here matters: with it, compiling is many times slower.
    SEPARATOR = "(?-i:[^\\p{L}\\p{N}]){1,3}"

    # Shorter words are too easily hit by accident once disguises are allowed.
    MIN_DISGUISED_LENGTH = 3

    module_function

    # NFKC with invisible characters removed. `spans[i]` is the [begin, end)
    # position in `string` that character `i` of the returned text came from.
    def fold(string, confusables: false)
      text = +""
      spans = []
      position = 0
      utf8(string).each_grapheme_cluster do |cluster|
        folded = fold_word(cluster)
        folded = folded.gsub(/[^\x00-\x7F]/) { |char| CONFUSABLES.fetch(char.downcase, char) } if confusables
        text << folded
        spans.concat([[position, position + cluster.length]] * folded.length)
        position += cluster.length
      end
      [text, spans]
    end

    def fold_word(word)
      return word if word.ascii_only?

      utf8(word).unicode_normalize(:nfkc).gsub(INVISIBLE, "")
    end

    def utf8(string)
      string.encode(Encoding::UTF_8)
    end

    # Matches `word` written with leetspeak, with "*" for an inner vowel, or
    # with something between *every* letter. Requiring every gap keeps "push-it"
    # from matching "shit"; requiring the ends to be free keeps "of a game" from
    # matching a three-letter word, even in `filter`, which matches substrings.
    def disguised_source(word)
      letters = word.downcase.scan(/[\p{L}\p{N}]/)
      return Regexp.escape(word) if letters.length < MIN_DISGUISED_LENGTH

      joined = letter_sources(word.downcase.chars).join
      spelled_out = letter_sources(letters).join(SEPARATOR)
      "(?:#{joined}|(?-i:(?<![\\p{L}\\p{N}]))#{spelled_out}(?-i:(?![\\p{L}\\p{N}])))"
    end

    def letter_sources(chars)
      chars.each_with_index.map do |char, index|
        options = char + LEET.fetch(char, "")
        options += "*" if VOWELS.include?(char) && index.positive? && index < chars.length - 1
        "[#{Regexp.escape(options)}]"
      end
    end
  end
end
