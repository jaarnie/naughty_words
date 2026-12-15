# frozen_string_literal: true

source "https://rubygems.org"

# Specify your gem's dependencies in naughty_words.gemspec
gemspec

group :development, :test do
  gem "rake", "~> 13.0"
  gem "rspec", "~> 3.0"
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

  # activesupport accepts minitest 6, but minitest 6 depends on prism, which
  # requires Ruby >= 3.3 -- so an unpinned minitest drags prism into the test
  # bundle and breaks the 3.1/3.2 jobs even with the :lint group excluded.
  # This is the version the lockfile carried before the RuboCop unpin.
  gem "minitest", "~> 5.25"
end

# RuboCop 1.9x depends on prism, which requires Ruby >= 3.3 -- newer than the
# gem itself supports. Isolating it means the test matrix can still run on
# 3.1/3.2 with BUNDLE_WITHOUT=lint; linting happens once, on a recent Ruby.
group :lint do
  gem "rubocop", "~> 1.21"
end

gem "pry", "~> 0.13.1"
