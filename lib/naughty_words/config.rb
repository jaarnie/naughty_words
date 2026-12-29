# frozen_string_literal: true

module NaughtyWords
  class Config
    # Ordered most severe first. Index order is load-bearing: `minimum_severity`
    # selects this list from the start up to and including the chosen level.
    SEVERITIES = %w[high medium low].freeze

    # How hard to look for disguised words; see `normalize_input=`.
    NORMALIZE_LEVELS = %i[basic aggressive].freeze

    DEFAULT_CACHE_TTL = 60

    class << self
      attr_accessor :word_boundaries, :use_built_in_lists
      attr_reader :minimum_severity, :normalize_input, :allow_overrides, :deny_overrides

      def configure
        yield self
      end

      def reset!
        @word_boundaries = true
        @use_built_in_lists = true
        @minimum_severity = nil # nil means check all severities
        @normalize_input = :basic
        @cache_ttl = nil # nil means default_cache_ttl
        @allow_overrides = []
        @deny_overrides = []
      end

      # nil means "consider every severity". Anything else must name a known
      # severity: an unrecognised value would otherwise silently drop the whole
      # DB deny list, so it raises rather than failing open.
      def minimum_severity=(value)
        if value.nil?
          @minimum_severity = nil
          return
        end

        normalized = value.to_s.strip.downcase
        unless SEVERITIES.include?(normalized)
          raise ArgumentError,
                "Invalid minimum_severity #{value.inspect}. Must be nil or one of: #{SEVERITIES.join(", ")}"
        end

        @minimum_severity = normalized
      end

      # false compares text as written. :basic also sees through fullwidth and
      # invisible characters. :aggressive adds leetspeak, lookalike letters and
      # spelled-out words, at some risk of false positives.
      def normalize_input=(value)
        level = value ? value.to_s.strip.downcase.to_sym : false
        unless level == false || NORMALIZE_LEVELS.include?(level)
          raise ArgumentError,
                "Invalid normalize_input #{value.inspect}. Must be false or one of: #{NORMALIZE_LEVELS.join(", ")}"
        end

        @normalize_input = level
      end

      # Worked out when read, because Rails may be loaded after this gem.
      def cache_ttl
        @cache_ttl || default_cache_ttl
      end

      # Seconds to remember words read from the database; 0, nil or false turns
      # that off.
      def cache_ttl=(value)
        seconds = value || 0
        unless seconds.is_a?(Numeric) && !seconds.negative?
          raise ArgumentError, "Invalid cache_ttl #{value.inspect}. Must be a number of seconds, or 0 to disable"
        end

        @cache_ttl = seconds.to_f
      end

      # override a word from the deny list to allow it
      def allow_word(word)
        word = word.to_s.strip
        return if word.empty?

        @allow_overrides << word.downcase
        @allow_overrides.uniq!
      end

      # override a word from the allow list to deny it
      def deny_word(word)
        word = word.to_s.strip
        return if word.empty?

        @deny_overrides << word.downcase
        @deny_overrides.uniq!
      end

      def remove_override(word)
        word = word.to_s.strip.downcase
        @allow_overrides.delete(word)
        @deny_overrides.delete(word)
      end

      private

      # Off in Rails' test environment: rolling back the transaction around each
      # test runs no callbacks, so words would leak from one test to the next.
      def default_cache_ttl
        testing = defined?(Rails) && Rails.respond_to?(:env) && Rails.env.test?
        testing ? 0 : DEFAULT_CACHE_TTL
      end
    end

    reset!
  end
end
