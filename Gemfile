# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in naughty_words.gemspec
gemspec

group :development, :test do
  gem "rake", "~> 13.0"
  gem "rspec", "~> 3.0"
  gem "sqlite3", "~> 2.10", ">= 2.10.2"
  gem "database_cleaner-active_record", "~> 2.0"
  gem "activerecord", "~> 8.0"

  # No longer a default gem in Ruby 3.5+/4.0; still required by the test
  # dependency chain, so declare it rather than relying on the default.
  gem "ostruct", "~> 0.6"
end

# Only needed to run the specs against these databases, as CI does. Optional, so
# a plain `bundle install` needs no database client libraries.
group :postgresql, optional: true do
  gem "pg", "~> 1.5"
end

group :mysql, optional: true do
  gem "trilogy", "~> 2.9"
end

# RuboCop 1.9x depends on prism, which requires Ruby >= 3.3 -- newer than the
# gem itself supports. Isolating it means the test matrix can still run on
# 3.1/3.2 with BUNDLE_WITHOUT=lint; linting happens once, on a recent Ruby.
group :lint do
  gem "rubocop", "~> 1.21"
end

gem "pry", "~> 0.13.1"
