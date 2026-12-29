# frozen_string_literal: true

require_relative "naughty_words/version"
require_relative "naughty_words/config"
require_relative "naughty_words/word_cache"
require_relative "naughty_words/word_list"
require_relative "naughty_words/base"

module NaughtyWords
  class Error < StandardError; end

  def self.configure
    Config.configure { |config| yield(config) }
  end

  class << self
    def check(string:)
      Base.profanity?(string: string)
    end

    # The denied words found, as they are listed, in order of appearance.
    def matches(string:)
      Base.matches(string: string)
    end

    def filter(string:, replacement: "*")
      Base.filter(string: string, replacement: replacement)
    end

    def show_list(list:, include_metadata: false)
      Base.show_list(list: list, include_metadata: include_metadata)
    end

    # Forget words remembered from the database. Only needed after changes that
    # skip callbacks, such as insert_all, update_all, delete_all or raw SQL.
    def reload!
      WordCache.clear
      nil
    end
  end
end
