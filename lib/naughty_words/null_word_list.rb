# frozen_string_literal: true

module NaughtyWords
  # Stands in for WordList while ActiveRecord is not loaded.
  class NullWordList
    def self.deny_list
      []
    end

    def self.allow_list
      []
    end
  end
end
