# frozen_string_literal: true

require "open3"
require "rbconfig"

# The rest of the suite loads ActiveRecord first, so these run in a new process.
RSpec.describe "Loading the gem before ActiveRecord" do
  let(:connect) do
    <<~RUBY
      require "active_record"
      ActiveRecord::Base.establish_connection("sqlite3::memory:")
      ActiveRecord::Schema.verbose = false
      ActiveRecord::Schema.define do
        create_table(:naughty_words_lists) { |t| %i[word list_type severity].each { |name| t.string name } }
      end
    RUBY
  end

  def run(script)
    lib = File.expand_path("../lib", __dir__)
    output, errors, status = Open3.capture3(RbConfig.ruby, "-I", lib, "-r", "naughty_words", "-e", script)
    expect(status).to be_success, errors
    output.split
  end

  it "uses database words" do
    expect(run(<<~RUBY)).to eq(%w[true true])
      #{connect}
      NaughtyWords::WordList.create!(word: "zork", list_type: "deny")
      puts NaughtyWords.check(string: "zork")
      puts NaughtyWords::WordList < ActiveRecord::Base
    RUBY
  end

  it "uses them even after WordList was used without ActiveRecord" do
    expect(run(<<~RUBY)).to eq(%w[0 false true])
      puts NaughtyWords::WordList.deny_list.size, NaughtyWords.check(string: "zork")
      #{connect}
      ActiveRecord::Base.connection.execute("INSERT INTO naughty_words_lists (word, list_type) VALUES ('zork', 'deny')")
      puts NaughtyWords.check(string: "zork")
    RUBY
  end

  it "still turns caching off in Rails' test environment" do
    expect(run(<<~RUBY)).to eq(%w[60 0 5.0])
      puts NaughtyWords::Config.cache_ttl
      module Rails; def self.env = Struct.new(:test?).new(true); end
      puts NaughtyWords::Config.cache_ttl
      NaughtyWords::Config.cache_ttl = 5
      puts NaughtyWords::Config.cache_ttl
    RUBY
  end

  it "still reports other missing constants" do
    expect { NaughtyWords::Nope }.to raise_error(NameError, /NaughtyWords::Nope/)
  end
end
