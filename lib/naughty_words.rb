# frozen_string_literal: true

require_relative "naughty_words/version"
require_relative "naughty_words/config"
require_relative "naughty_words/word_cache"
require_relative "naughty_words/null_word_list"
require_relative "naughty_words/base"

module NaughtyWords
  class Error < StandardError; end

  def self.configure
    Config.configure { |config| yield(config) }
  end

  class << self
    # Resolves WordList when it is first used, because ActiveRecord may be loaded
    # after this gem. NullWordList is returned but never assigned, so the model
    # can still take its place.
    def const_missing(name)
      return super unless name == :WordList
      return NullWordList unless defined?(ActiveRecord::Base)

      # Rather than `require`, so other threads wait for the whole class.
      autoload(:WordList, File.expand_path("naughty_words/word_list.rb", __dir__))
      const_get(:WordList)
    end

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

# Usually ActiveRecord is already here, so define the model straight away: apps
# can then reopen it with the `class` keyword too.
require "active_record" if defined?(ActiveRecord)
NaughtyWords::WordList if defined?(ActiveRecord::Base)
