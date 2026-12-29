# frozen_string_literal: true

NaughtyWords.configure do |config|
  # Match whole words only (default: true). Set false to allow substrings.
  config.word_boundaries = true

  # Include built-in allow/deny lists (default: true).
  config.use_built_in_lists = true

  # Optional: only consider DB deny words at or above this severity.
  # One of: "high", "medium", "low"; nil means all severities.
  config.minimum_severity = nil

  # How hard to look for disguised words (default: :basic).
  # :aggressive adds leetspeak ("sh1t"), lookalike letters and spelled-out words
  # ("f.u.c.k"), at some risk of false positives. false turns it off.
  config.normalize_input = :basic

  # Seconds to remember words read from the database (default: 60). Words changed
  # in another process take up to this long to apply here. 0 turns it off.
  # config.cache_ttl = 60
end
