# frozen_string_literal: true

require_relative "config"
require_relative "masker"
require_relative "view"
require_relative "word_cache"

module NaughtyWords
  class Base
    class << self
      def profanity?(string:)
        validate_input!(string)
        denied_matches(string, word_boundaries: Config.word_boundaries).any?
      end

      # The listed words `profanity?` found, in order of appearance. Where they
      # overlap, only the longest is reported, as in `filter`.
      def matches(string:)
        validate_input!(string)
        found = denied_matches(string, word_boundaries: Config.word_boundaries)
        words = found.reverse.to_h { |match| [match.range, match.word] }
        Masker.longest(words.keys, string.length).sort_by(&:begin).map { |range| words[range].dup }.uniq
      end

      def filter(string:, replacement: "*")
        validate_input!(string)
        validate_replacement!(replacement)

        # Deliberately ignores Config.word_boundaries: filter masks substrings.
        Masker.mask(string, denied_matches(string, word_boundaries: false).map(&:range), replacement)
      end

      def show_list(list:, include_metadata: false)
        validate_list!(list)

        # db_table_available? also covers `defined?(WordList)` and
        # `defined?(ActiveRecord::Base)`; without it this was the one DB read
        # that could surface an error when the table is missing.
        if include_metadata && db_table_available?
          WordList.where(list_type: list)
        else
          words = []
          words += (list == "deny" ? deny_list_from_files : allow_list_from_files) if Config.use_built_in_lists
          words += (list == "deny" ? deny_list_from_db : allow_list_from_db)
          # Copies, so callers cannot change the remembered lists.
          words.map(&:dup)
        end
      end

      private

      # Where denied words occur in `string`. An allowed word only clears denied
      # matches that lie entirely inside it, never the rest of the string, and
      # only within the same view: "shit.ake" must not pass as "shitake".
      # Runtime denies can only be cleared by runtime allows.
      def denied_matches(string, word_boundaries:)
        deny_words = deny_list_words
        allow_words = nil

        View.all(string, Config.normalize_input).flat_map do |view|
          find = ->(words) { view.matches(words, word_boundaries: word_boundaries) }
          runtime_allowed = find.call(Config.allow_overrides)
          denied = find.call(deny_words)
          if denied.any?
            allow_words ||= allow_list_words
            denied = View.unshielded(denied, runtime_allowed + find.call(allow_words))
          end
          runtime_denied = find.call(Config.deny_overrides)
          denied + View.unshielded(runtime_denied, runtime_allowed)
        end
      end

      def deny_list_words
        words = deny_list_from_db
        words += deny_list_from_files if Config.use_built_in_lists
        words
      end

      def allow_list_words
        words = allow_list_from_db
        words += allow_list_from_files if Config.use_built_in_lists
        words
      end

      def deny_list_from_files
        @deny_list_from_files ||= load_list(deny_list_path)
      end

      def allow_list_from_files
        @allow_list_from_files ||= load_list(allow_list_path)
      end

      def deny_list_from_db
        return [] unless defined?(ActiveRecord::Base)
        query = WordList.deny_list

        # Config validates minimum_severity on assignment. If an unknown value
        # reaches here anyway, fall back to considering every severity rather
        # than discarding the whole deny list.
        min_index = Config.minimum_severity && Config::SEVERITIES.index(Config.minimum_severity)
        query = query.where(severity: Config::SEVERITIES[0..min_index]) if min_index

        words_from_db(query)
      rescue StandardError
        []
      end

      def allow_list_from_db
        return [] unless defined?(ActiveRecord::Base)
        words_from_db(WordList.allow_list)
      rescue StandardError
        []
      end

      def words_from_db(relation)
        WordCache.fetch(relation, ttl: Config.cache_ttl) { db_table_available? }
      end

      def deny_list_path
        File.join(File.dirname(File.expand_path(__FILE__)), "config/deny_list.txt")
      end

      def allow_list_path
        File.join(File.dirname(File.expand_path(__FILE__)), "config/allow_list.txt")
      end

      def load_list(path)
        File.readlines(path, chomp: true).reject(&:empty?)
      rescue Errno::ENOENT
        raise Error, "List file not found: #{path}"
      rescue IOError => e
        raise Error, "Failed to read list: #{e.message}"
      end

      def validate_input!(string)
        raise ArgumentError, "Input string cannot be nil" if string.nil?
        raise ArgumentError, "Input string must be a String" unless string.is_a?(String)
      end

      def validate_replacement!(replacement)
        raise ArgumentError, "Replacement cannot be nil" if replacement.nil?
        raise ArgumentError, "Replacement must be a String" unless replacement.is_a?(String)
        raise ArgumentError, "Replacement cannot be empty" if replacement.empty?
      end

      def validate_list!(list)
        valid_lists = ["deny", "allow"]
        unless valid_lists.include?(list)
          raise ArgumentError, "Invalid list type. Must be one of: #{valid_lists.join(', ')}"
        end
      end

      def db_table_available?
        return false unless defined?(WordList) && defined?(ActiveRecord::Base)
        conn = ActiveRecord::Base.connection
        conn.data_source_exists?(WordList.table_name)
      rescue StandardError
        false
      end
    end
  end
end
