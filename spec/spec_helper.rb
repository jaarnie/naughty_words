# frozen_string_literal: true

require "bundler/setup"
require "active_record"
require "database_cleaner-active_record"
require "erb"

# Not DATABASE_URL, which may point at a real app's database: the specs drop and
# empty the word list table.
ActiveRecord::Base.establish_connection(
  ENV.fetch("NAUGHTY_WORDS_TEST_DATABASE_URL", "sqlite3::memory:")
)

# Run the migration the install generator ships, so the specs cover it too.
template = File.expand_path(
  "../lib/generators/naughty_words/install/templates/create_naughty_words_lists.rb", __dir__
)
eval(ERB.new(File.read(template)).result, TOPLEVEL_BINDING, template) # rubocop:disable Security/Eval

ActiveRecord::Migration.suppress_messages do
  ActiveRecord::Base.connection.drop_table(:naughty_words_lists, if_exists: true)
  CreateNaughtyWordsLists.new.migrate(:up)
end

require "naughty_words"

RSpec.configure do |config|
  config.example_status_persistence_file_path = ".rspec_status"

  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end

  config.before(:suite) do
    DatabaseCleaner[:active_record].strategy = :transaction
    DatabaseCleaner[:active_record].clean_with(:truncation)
  end

  config.around(:each) do |example|
    DatabaseCleaner[:active_record].cleaning do
      example.run
    end
  end

  config.before(:each) do
    NaughtyWords::Config.reset!
    NaughtyWords.reload!
  end
end
