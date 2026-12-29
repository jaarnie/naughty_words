# frozen_string_literal: true

RSpec.describe "Options for a single call" do
  describe "allow and deny" do
    it "allows a word for that call only" do
      expect(NaughtyWords.check(string: "fuck", allow: ["Fuck "])).to be false
      expect(NaughtyWords.matches(string: "fuck shit", allow: ["fuck"])).to eq(["shit"])
      expect(NaughtyWords.filter(string: "fuck shit", allow: ["fuck"])).to eq("fuck ****")
      expect(NaughtyWords.check(string: "fuck")).to be true
    end

    it "denies a word for that call only" do
      expect(NaughtyWords.check(string: "a zork", deny: ["ZORK"])).to be true
      expect(NaughtyWords.matches(string: "a zork", deny: ["zork"])).to eq(["zork"])
      expect(NaughtyWords.filter(string: "a zork", deny: ["zork"])).to eq("a ****")
      expect(NaughtyWords.check(string: "a zork")).to be false
    end

    it "accepts a single word, symbols and nil, and ignores blanks" do
      expect(NaughtyWords.check(string: "fuck", allow: "fuck")).to be false
      expect(NaughtyWords.check(string: "zork", deny: :zork)).to be true
      expect(NaughtyWords.check(string: "hello", allow: nil, deny: ["", " ", nil])).to be false
    end

    it "outranks the runtime overrides and the lists" do
      NaughtyWords::Config.allow_word("zork")
      NaughtyWords::Config.deny_word("blarg")
      expect(NaughtyWords.check(string: "zork", deny: ["zork"])).to be true
      expect(NaughtyWords.check(string: "blarg", allow: ["blarg"])).to be false
      expect(NaughtyWords.check(string: "shitake", deny: ["shitake"])).to be true
    end

    it "prefers allow when a word is given as both" do
      expect(NaughtyWords.check(string: "zork", allow: ["zork"], deny: ["zork"])).to be false
    end

    it "does not leak between threads" do
      results = Array.new(8) do |index|
        Thread.new { Array.new(50) { NaughtyWords.check(string: "fuck", allow: index.even? ? ["fuck"] : []) }.uniq }
      end.map(&:value)
      expect(results).to eq([[false], [true]] * 4)
    end
  end

  describe "filter strategies" do
    def filter(string, strategy, **options)
      NaughtyWords.filter(string: string, strategy: strategy, **options)
    end

    it "has named ones" do
      expect(filter("Fuck this shit!", :redacted)).to eq("[redacted] this [redacted]!")
      expect(filter("Fuck this shit!", :first_letter)).to eq("F*** this s***!")
      expect(filter("fuck this asshole", :grawlix)).to eq("@\#$% this @\#$%&!@")
    end

    it "gives a custom one each word as it was written" do
      seen = []
      expect(filter("Fuck a SHIT", ->(word) { seen << word && "" })).to eq(" a ")
      expect(seen).to eq(%w[Fuck SHIT])
    end

    it "accepts any object with call, and any result" do
      strategy = Object.new
      def strategy.call(word) = word.length
      expect(filter("fuck", strategy)).to eq("4")
    end

    it "inserts the result literally" do
      expect(filter("fuck", ->(_) { "\\0" })).to eq("\\0")
    end

    it "takes precedence over replacement" do
      expect(filter("fuck", :redacted, replacement: "@")).to eq("[redacted]")
    end

    it "replaces a disguised word whole" do
      NaughtyWords::Config.normalize_input = :aggressive
      expect(filter("a f.u.c.k b", :redacted)).to eq("a [redacted] b")
    end

    it "leaves clean text alone" do
      expect(filter("shitake", :redacted)).to eq("shitake")
      expect(filter("", :redacted)).to eq("")
    end

    it "rejects an unknown one, even for clean text" do
      expect { filter("hello", :nope) }.to raise_error(ArgumentError, /:nope.*redacted, first_letter, grawlix/)
    end
  end
end
