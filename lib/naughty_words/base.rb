# frozen_string_literal: true

require_relative "config"

module NaughtyWords
  class Base
    class << self
      def profanity?(string:)
        validate_input!(string)
        normalized_string = normalize_string(string)

        return false if word_in_list?(normalized_string, Config.allow_overrides)
        return true if word_in_list?(normalized_string, Config.deny_overrides)

        return false if Config.use_built_in_lists && word_in_list?(normalized_string, allow_list_from_files)
        return false if word_in_list?(normalized_string, allow_list_from_db)

        return true if Config.use_built_in_lists && word_in_list?(normalized_string, deny_list_from_files)
        return true if word_in_list?(normalized_string, deny_list_from_db)

        false
      end

      def filter(string:, replacement: "*")
        validate_input!(string)
        validate_replacement!(replacement)
        result = string.dup

        words_to_filter.each do |word|
          next if word.empty?
          mask = (replacement * word.length)[0, word.length]
          # Block form: the return value is used verbatim. The two-argument form
          # treats the replacement as a template, so a replacement containing
          # "\\0" or "\\" would expand backreferences instead of masking.
          result.gsub!(/#{Regexp.escape(word)}/i) { mask }
        end

        result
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
          words
        end
      end

      private

      # The deny pool `filter` masks, longest first so that a longer denied word
      # is replaced before any shorter one nested inside it. Allow lists are
      # subtracted by exact match only -- they do not shield their substrings;
      # see the README's "Filtering details".
      def words_to_filter
        words = Config.deny_overrides.dup
        words += deny_list_from_files if Config.use_built_in_lists
        words += deny_list_from_db
        words -= Config.allow_overrides
        words -= allow_list_from_files if Config.use_built_in_lists
        words -= allow_list_from_db
        words.sort_by(&:length).reverse
      end

      def deny_list_from_files
        @deny_list_from_files ||= load_list(deny_list_path)
      end

      def allow_list_from_files
        @allow_list_from_files ||= load_list(allow_list_path)
      end

      def deny_list_from_db
        return [] unless db_table_available?
        query = WordList.deny_list

        # Config validates minimum_severity on assignment. If an unknown value
        # reaches here anyway, fall back to considering every severity rather
        # than discarding the whole deny list.
        min_index = Config.minimum_severity && Config::SEVERITIES.index(Config.minimum_severity)
        query = query.where(severity: Config::SEVERITIES[0..min_index]) if min_index

        query.pluck(:word)
      rescue StandardError
        []
      end

      def allow_list_from_db
        return [] unless db_table_available?
        WordList.allow_list.pluck(:word)
      rescue StandardError
        []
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

      def word_in_list?(string, list)
        list.any? do |word|
          normalized_word = normalize_string(word)
          word_match?(string, normalized_word)
        end
      end

      def normalize_string(str)
        str.downcase
      end

      def word_match?(string, word)
        pattern = Config.word_boundaries ? 
          /(?:^|[^a-zA-Z0-9])#{Regexp.escape(word)}(?:$|[^a-zA-Z0-9])/i : 
          /#{Regexp.escape(word)}/i
        string.match?(pattern)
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
