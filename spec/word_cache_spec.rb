# frozen_string_literal: true

RSpec.describe NaughtyWords::WordCache do
  def queries(&block)
    count = 0
    counter = ->(*, payload) { count += 1 unless %w[SCHEMA TRANSACTION].include?(payload[:name]) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end

  def flagged?(string)
    NaughtyWords.check(string: string)
  end

  # Changes a word the way another process would: this one is not told.
  def change_elsewhere(from, to)
    NaughtyWords::WordList.where(word: from).update_all(word: to)
  end

  before { NaughtyWords::WordList.create!(word: "zork", list_type: "deny", severity: "low") }

  it "queries once, then answers from memory" do
    expect(queries { flagged?("zork") }).to be_positive
    expect(queries { 5.times { flagged?("zork") } }).to eq(0)
    expect(queries { NaughtyWords.filter(string: "zork") }).to eq(0)
  end

  it "remembers an empty list too" do
    NaughtyWords::WordList.find_by(word: "zork").destroy!
    flagged?("fuck")
    expect(queries { flagged?("fuck") }).to eq(0)
  end

  describe "changes in this process" do
    before { flagged?("zork") }

    it "applies a new word at once" do
      NaughtyWords::WordList.create!(word: "blarg", list_type: "deny")
      expect(flagged?("blarg")).to be true
    end

    it "applies an edit at once" do
      NaughtyWords::WordList.find_by(word: "zork").update!(word: "blarg")
      expect(flagged?("zork")).to be false
      expect(flagged?("blarg")).to be true
    end

    it "applies a deletion at once" do
      NaughtyWords::WordList.find_by(word: "zork").destroy!
      expect(flagged?("zork")).to be false
    end

    it "sees its own change inside a transaction, and forgets it on rollback" do
      NaughtyWords::WordList.transaction(requires_new: true) do
        NaughtyWords::WordList.create!(word: "blarg", list_type: "deny")
        expect(flagged?("blarg")).to be true
        raise ActiveRecord::Rollback
      end
      expect(flagged?("blarg")).to be false
    end
  end

  describe "changes this process is not told about" do
    before { flagged?("zork") }

    it "applies them once cache_ttl has passed" do
      change_elsewhere("zork", "blarg")
      expect(flagged?("blarg")).to be false

      later = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 61
      allow(described_class).to receive(:now).and_return(later)
      expect(flagged?("blarg")).to be true
    end

    it "applies them after reload!" do
      change_elsewhere("zork", "blarg")
      NaughtyWords.reload!
      expect(flagged?("blarg")).to be true
    end
  end

  it "does not remember words read before a change that landed during the query" do
    relation = NaughtyWords::WordList.deny_list
    allow(relation).to receive(:pluck).and_wrap_original do |pluck, *columns|
      pluck.call(*columns).tap { described_class.clear }
    end
    described_class.fetch(relation, ttl: 60) { true }

    expect(queries { flagged?("zork") }).to be_positive
  end

  it "does not refresh from Rails' per-request query cache" do
    ActiveRecord::Base.cache do
      flagged?("zork")
      described_class.clear
      expect(queries { flagged?("zork") }).to be_positive
      described_class.clear
      cached = []
      ActiveSupport::Notifications.subscribed(->(*, payload) { cached << payload[:cached] }, "sql.active_record") do
        flagged?("zork")
      end
      expect(cached.compact).to be_empty
    end
  end

  it "keeps severities apart" do
    expect(flagged?("zork")).to be true
    NaughtyWords::Config.minimum_severity = "high"
    expect(flagged?("zork")).to be false
  end

  it "keeps differently scoped lists apart, such as one per tenant" do
    NaughtyWords::WordList.create!(word: "blarg", list_type: "deny", category: "b")
    lists = %w[b c].map do |tenant|
      described_class.fetch(NaughtyWords::WordList.deny_list.where(category: tenant), ttl: 60) { true }
    end
    expect(lists).to eq([["blarg"], []])
  end

  if ActiveRecord::Base.connection.adapter_name == "PostgreSQL"
    it "keeps PostgreSQL schemas apart" do
      connection = ActiveRecord::Base.connection
      connection.execute("CREATE SCHEMA tenant_b")
      connection.execute("CREATE TABLE tenant_b.naughty_words_lists (LIKE public.naughty_words_lists INCLUDING ALL)")
      original = connection.schema_search_path
      expect(flagged?("zork")).to be true

      connection.schema_search_path = "tenant_b"
      expect(flagged?("zork")).to be false
      connection.schema_search_path = original
      expect(flagged?("zork")).to be true
    ensure
      connection.schema_search_path = original
    end
  end

  it "does not remember a missing table" do
    connection = ActiveRecord::Base.connection
    allow(connection).to receive(:data_source_exists?).and_return(false)
    expect(flagged?("zork")).to be false

    allow(connection).to receive(:data_source_exists?).and_call_original
    expect(flagged?("zork")).to be true
  end

  it "does not let callers change the remembered words" do
    NaughtyWords.show_list(list: "deny").each { |word| word.replace("x") }
    expect(flagged?("zork")).to be true
    expect(flagged?("fuck")).to be true
  end

  describe "cache_ttl" do
    it "defaults to 60 seconds" do
      expect(NaughtyWords::Config.cache_ttl).to eq(60)
    end

    it "is off by default in Rails' test environment" do
      stub_const("Rails", double(env: double(test?: true)))
      NaughtyWords::Config.reset!
      expect(NaughtyWords::Config.cache_ttl).to eq(0)
    end

    [0, nil, false].each do |off|
      it "queries every time when set to #{off.inspect}" do
        NaughtyWords::Config.cache_ttl = off
        flagged?("zork")
        change_elsewhere("zork", "blarg")
        expect(flagged?("blarg")).to be true
      end
    end

    it "rejects anything that is not a number of seconds" do
      ["60", -1, true].each do |value|
        expect { NaughtyWords::Config.cache_ttl = value }.to raise_error(ArgumentError)
      end
    end
  end
end
