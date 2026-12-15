# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in naughty_words.gemspec
gemspec

group :development, :test do
  gem "rake", "~> 13.0"
  gem "rspec", "~> 3.0"
  gem "rubocop", "~> 1.21"
  gem "sqlite3", "~> 1.4"
  gem "database_cleaner-active_record", "~> 2.0"
  gem "activerecord", "~> 7.0"

  # RuboCop >= 1.9x depends on json, which would otherwise resolve to 3.x and
  # shadow the default gem. json 3 dropped the `quirks_mode` keyword that
  # activesupport 7.2's JSON encoder still passes, breaking `t.json` columns in
  # the spec schema. Drop this pin when the activerecord pin moves to 8.x.
  gem "json", "~> 2.7"

  # No longer a default gem in Ruby 3.5+/4.0; still required by the test
  # dependency chain, so declare it rather than relying on the default.
  gem "ostruct", "~> 0.6"
end

gem "pry", "~> 0.13.1"
