# frozen_string_literal: true

RSpec.describe NaughtyWords::Base do
  describe ".profanity?" do
    context "with invalid input" do
      it "raises ArgumentError for nil input" do
        expect { described_class.profanity?(string: nil) }.to raise_error(ArgumentError)
      end

      it "raises ArgumentError for non-string input" do
        expect { described_class.profanity?(string: 123) }.to raise_error(ArgumentError)
      end
    end

    context "with default configuration" do
      it "returns true when string contains word from deny list" do
        string = "fuck you"
        expect(described_class.profanity?(string: string)).to be true
      end

      it "returns false when string contains word from allow list" do
        string = "scunthorpe"
        expect(described_class.profanity?(string: string)).to be false
      end

      it "returns false when string contains no profanity" do
        string = "hello world"
        expect(described_class.profanity?(string: string)).to be false
      end
    end

    context "with word boundaries" do
      before do
        NaughtyWords::Config.configure { |config| config.word_boundaries = true }
      end

      after do
        NaughtyWords::Config.reset!
      end

      it "matches whole words only" do
        expect(described_class.profanity?(string: "fuck")).to be true
        expect(described_class.profanity?(string: "fuckthis")).to be false
        expect(described_class.profanity?(string: "this_fuck_that")).to be true
      end
    end

    context "without word boundaries" do
      before do
        NaughtyWords::Config.configure { |config| config.word_boundaries = false }
      end

      after do
        NaughtyWords::Config.reset!
      end

      it "matches substrings" do
        expect(described_class.profanity?(string: "fuck")).to be true
        expect(described_class.profanity?(string: "fuckthis")).to be true
        expect(described_class.profanity?(string: "this_fuck_that")).to be true
        expect(described_class.profanity?(string: "motherfucker")).to be true
      end

      it "filters substrings" do
        expect(described_class.filter(string: "fuckthis")).to eq("****this")
        expect(described_class.filter(string: "motherfucker")).to eq("************")
        expect(described_class.filter(string: "this_fuck_that")).to eq("this_****_that")
        expect(described_class.filter(string: "fuck this and fuck that")).to eq("**** this and **** that")
      end
    end

    context "with word overrides" do
      after do
        NaughtyWords::Config.reset!
      end

      it "allows overridden deny list words" do
        string = "fuck"  # This is in the deny list
        expect(described_class.profanity?(string: string)).to be true

        NaughtyWords::Config.allow_word("fuck")
        expect(described_class.profanity?(string: string)).to be false
      end

      it "denies overridden allow list words" do
        string = "scunthorpe"  # This is in the allow list
        expect(described_class.profanity?(string: string)).to be false

        NaughtyWords::Config.deny_word("scunthorpe")
        expect(described_class.profanity?(string: string)).to be true
      end

      it "handles removing overrides" do
        string = "fuck"
        NaughtyWords::Config.allow_word("fuck")
        expect(described_class.profanity?(string: string)).to be false

        NaughtyWords::Config.remove_override("fuck")
        expect(described_class.profanity?(string: string)).to be true
      end

      it "affects filtering" do
        string = "fuck shit"  # Both in deny list
        NaughtyWords::Config.allow_word("fuck")
        expect(described_class.filter(string: string)).to eq("fuck ****")
      end

      it "is case insensitive" do
        string = "FUCK"
        NaughtyWords::Config.allow_word("fuck")
        expect(described_class.profanity?(string: string)).to be false
      end

      it "handles multiple overrides" do
        string = "fuck shit cunt"  # All in deny list
        NaughtyWords::Config.allow_word("fuck")
        NaughtyWords::Config.allow_word("shit")
        expect(described_class.filter(string: string)).to eq("fuck shit ****")
      end
    end
  end

  describe "built-in deny list" do
    it "covers common forms of the words on it" do
      %w[fucked fucks fuckin shits shitting assholes arseholes cunts twats wankers motherfucking].each do |word|
        expect(described_class.profanity?(string: "you #{word}!")).to be(true), "expected #{word} to be denied"
        expect(described_class.filter(string: word)).to eq("*" * word.length)
      end
    end

    it "catches disguised forms at :aggressive" do
      NaughtyWords::Config.normalize_input = :aggressive
      expect(described_class.profanity?(string: "fuck3d")).to be true
      expect(described_class.profanity?(string: "a$$h0les")).to be true
    end

    it "has no duplicates or blank entries" do
      words = described_class.show_list(list: "deny")
      expect(words).to eq(words.map { |word| word.strip.downcase }.uniq)
    end
  end

  describe "built-in allow list" do
    it "keeps filter from damaging ordinary words that contain a denied one" do
      text = "Saltwater smartwatches, swanky wristwatches, a mishit, Yamashita, a Wankel engine"

      [false, :basic, :aggressive].each do |level|
        NaughtyWords::Config.normalize_input = level
        expect(described_class.filter(string: text)).to eq(text)
        expect(described_class.profanity?(string: text)).to be false
      end
    end

    it "has no entry that is itself denied" do
      denied = described_class.show_list(list: "deny")
      expect(described_class.show_list(list: "allow") & denied).to be_empty
    end

    # Allowing "snigger" would let the slur through in run-together text.
    it "still masks a slur run together with the word before it" do
      expect(described_class.filter(string: "thatsnigger")).to eq("thats******")
    end

    it "still masks the denied word on its own" do
      expect(described_class.filter(string: "saltwater twat, swanky wank")).to eq("saltwater ****, swanky ****")
    end
  end

  describe ".profanity? allow list interaction" do
    it "is not cleared by an allowed word elsewhere in the string" do
      expect(described_class.profanity?(string: "fuck you, scunthorpe")).to be true
      expect(described_class.profanity?(string: "sex fuck")).to be true
    end

    it "is not cleared by a DB-allowed word elsewhere in the string" do
      NaughtyWords::WordList.create!(word: "hello", list_type: "allow")
      expect(described_class.profanity?(string: "hello fuck")).to be true
      expect(described_class.profanity?(string: "hello")).to be false
    end

    it "is not cleared by a runtime-allowed word elsewhere in the string" do
      NaughtyWords::Config.allow_word("fuck")
      expect(described_class.profanity?(string: "fuck")).to be false
      expect(described_class.profanity?(string: "fuck shit")).to be true
    end

    it "does not let an allowed word clear a runtime deny elsewhere in the string" do
      NaughtyWords::Config.allow_word("hello")
      NaughtyWords::Config.deny_word("blocked")
      expect(described_class.profanity?(string: "hello blocked")).to be true
    end

    it "clears a denied word inside an allowed phrase" do
      NaughtyWords::Config.allow_word("holy shit")
      expect(described_class.profanity?(string: "holy shit")).to be false
      expect(described_class.profanity?(string: "holy shit, shit")).to be true
    end

    it "protects allowed words without word boundaries" do
      NaughtyWords::Config.word_boundaries = false
      expect(described_class.profanity?(string: "shitake scunthorpe")).to be false
      expect(described_class.profanity?(string: "shitake shit")).to be true
    end
  end

  describe ".filter" do
    context "with invalid input" do
      it "raises ArgumentError for nil input" do
        expect { described_class.filter(string: nil) }.to raise_error(ArgumentError)
      end

      it "raises ArgumentError for non-string input" do
        expect { described_class.filter(string: 123) }.to raise_error(ArgumentError)
      end

      it "raises ArgumentError for nil replacement" do
        expect { described_class.filter(string: "test", replacement: nil) }.to raise_error(ArgumentError)
      end

      it "raises ArgumentError for empty replacement" do
        expect { described_class.filter(string: "test", replacement: "") }.to raise_error(ArgumentError)
      end
    end

    context "with default configuration" do
      it "replaces profanity with asterisks" do
        string = "fuck you"
        expect(described_class.filter(string: string)).to eq("**** you")
      end

      it "preserves original string length" do
        string = "fuck this shit"
        result = described_class.filter(string: string)
        expect(result.length).to eq(string.length)
      end

      it "uses custom replacement character" do
        string = "fuck you"
        expect(described_class.filter(string: string, replacement: "#")).to eq("#### you")
      end

      it "handles integer replacements" do
        string = "fuck you"
        expect(described_class.filter(string: string, replacement: "5")).to eq("5555 you")
      end

      it "preserves original word length with multi-character replacement" do
        string = "fuck you"
        result = described_class.filter(string: string, replacement: "@@")
        expect(result).to eq("@@@@ you")
        expect(result.length).to eq(string.length)
      end

      it "doesn't modify strings without profanity" do
        string = "hello world"
        expect(described_class.filter(string: string)).to eq(string)
      end

      it "handles consecutive profanities" do
        string_1 = "fuckfuckfuckhello"
        string_2 = "fuckthisshitusername"
        string_3 = "fuck_this_shitty_fucking_validation"

        expect(described_class.filter(string: string_1)).to eq("************hello")
        expect(described_class.filter(string: string_2)).to eq("****this****username")
        expect(described_class.filter(string: string_3)).to eq("****_this_******_*******_validation")
      end
    end
  end

  describe ".show_list" do
    context "with invalid input" do
      it "raises ArgumentError for invalid list type" do
        expect { described_class.show_list(list: "invalid") }.to raise_error(ArgumentError)
      end
    end

    context "with valid input" do
      it "returns array of words for deny list" do
        expect(described_class.show_list(list: "deny")).to include("fuck")
      end

      it "returns array of words for allow list" do
        expect(described_class.show_list(list: "allow")).to include("scunthorpe")
      end
    end

    context "with include_metadata: true" do
      before do
        NaughtyWords::WordList.create!(word: "testword", list_type: "deny")
      end

      it "returns an ActiveRecord::Relation" do
        result = described_class.show_list(list: "deny", include_metadata: true)
        expect(result).to be_a(ActiveRecord::Relation)
      end

      it "returns records matching the given list type" do
        result = described_class.show_list(list: "deny", include_metadata: true)
        expect(result.map(&:word)).to include("testword")
      end

      it "does not include records from the other list type" do
        NaughtyWords::WordList.create!(word: "allowedword", list_type: "allow")
        result = described_class.show_list(list: "deny", include_metadata: true)
        expect(result.map(&:word)).not_to include("allowedword")
      end
    end
  end

  describe "use_built_in_lists toggling" do
    it "built-in deny words are not matched when use_built_in_lists is false" do
      NaughtyWords::Config.use_built_in_lists = false
      expect(described_class.profanity?(string: "fuck")).to be false
    end

    it "built-in deny words are matched again after re-enabling use_built_in_lists" do
      NaughtyWords::Config.use_built_in_lists = false
      described_class.profanity?(string: "fuck")
      NaughtyWords::Config.use_built_in_lists = true
      expect(described_class.profanity?(string: "fuck")).to be true
    end

    it "built-in allow words are honoured again after re-enabling use_built_in_lists" do
      NaughtyWords::Config.use_built_in_lists = false
      described_class.profanity?(string: "scunthorpe")
      NaughtyWords::Config.use_built_in_lists = true
      expect(described_class.profanity?(string: "scunthorpe")).to be false
    end
  end

  describe ".filter allow list interaction" do
    it "does not mask a word in the DB allow list even if it matches a built-in deny word" do
      NaughtyWords::WordList.create!(word: "fuck", list_type: "allow")
      expect(described_class.filter(string: "fuck you")).to eq("fuck you")
    end

    it "still masks other denied words in the same string" do
      NaughtyWords::WordList.create!(word: "fuck", list_type: "allow")
      expect(described_class.filter(string: "fuck shit")).to eq("fuck ****")
    end

    it "leaves a file-allowed word intact even if the DB denies it" do
      NaughtyWords::WordList.create!(word: "scunthorpe", list_type: "deny")
      expect(described_class.filter(string: "visit scunthorpe")).to eq("visit scunthorpe")
    end

    it "masks a denied word elsewhere in a string that also contains an allowed word" do
      expect(described_class.filter(string: "shit, SHITAKE, shit")).to eq("****, SHITAKE, ****")
    end

    it "protects an allowed word inside a longer one" do
      expect(described_class.filter(string: "shitakes")).to eq("shitakes")
    end

    it "masks a denied word that only partly overlaps an allowed one" do
      NaughtyWords::WordList.create!(word: "thisshi", list_type: "allow")
      expect(described_class.filter(string: "thisshit")).to eq("this****")
    end

    it "masks a longer denied word that contains an allowed one" do
      NaughtyWords::Config.allow_word("fuck")
      expect(described_class.filter(string: "motherfucker")).to eq("************")
    end

    it "protects words allowed at runtime" do
      NaughtyWords::Config.allow_word("shittah")
      expect(described_class.filter(string: "shittah shit")).to eq("shittah ****")
    end

    it "does not protect built-in allowed words when built-in lists are off" do
      NaughtyWords::Config.use_built_in_lists = false
      NaughtyWords::WordList.create!(word: "shit", list_type: "deny")
      expect(described_class.filter(string: "shitake")).to eq("****ake")
    end

    it "lets a runtime deny beat the allow lists, as check does" do
      NaughtyWords::Config.deny_word("scunthorpe")
      expect(described_class.profanity?(string: "scunthorpe")).to be true
      expect(described_class.filter(string: "scunthorpe")).to eq("**********")
    end

    it "lets a runtime allow beat a runtime deny, as check does" do
      NaughtyWords::Config.deny_word("scunthorpe")
      NaughtyWords::Config.allow_word("scunthorpe")
      expect(described_class.profanity?(string: "scunthorpe")).to be false
      expect(described_class.filter(string: "scunthorpe")).to eq("scunthorpe")
    end

    it "keeps allowed words protected after a match shorter than the denied word" do
      # Case-insensitively, "\u00DF" matches "ss", so this match is one character
      # shorter than "xss". The mask must not shift what follows it.
      NaughtyWords::Config.deny_word("xss")
      expect(described_class.filter(string: "x\u00DF shitake")).to eq("** shitake")
    end
  end

  describe ".filter replacement escaping" do
    it "masks rather than expanding a replacement containing a backreference" do
      # "\\0" is two characters, so a length-preserving mask of a 4-letter word
      # is two repetitions of it -- not an expansion of the matched text.
      expect(described_class.filter(string: "fuck", replacement: "\\0")).to eq("\\0\\0")
    end

    it "preserves word length for a replacement containing a backreference" do
      expect(described_class.filter(string: "fuck", replacement: "\\0").length).to eq(4)
    end

    it "does not reproduce the denied word when the replacement looks like a template" do
      expect(described_class.filter(string: "fuck", replacement: "\\0")).not_to include("fuck")
    end

    it "preserves word length for a replacement containing a backslash" do
      expect(described_class.filter(string: "fuck", replacement: "\\").length).to eq(4)
    end
  end

  describe "minimum_severity validation" do
    before do
      NaughtyWords::WordList.create!(word: "dbword", list_type: "deny", severity: "high")
    end

    it "accepts nil and considers every severity" do
      NaughtyWords::Config.minimum_severity = nil
      expect(described_class.profanity?(string: "dbword")).to be true
    end

    it "accepts a valid severity string" do
      NaughtyWords::Config.minimum_severity = "high"
      expect(described_class.profanity?(string: "dbword")).to be true
    end

    it "normalizes a symbol rather than silently dropping the DB deny list" do
      NaughtyWords::Config.minimum_severity = :high
      expect(NaughtyWords::Config.minimum_severity).to eq("high")
      expect(described_class.profanity?(string: "dbword")).to be true
    end

    it "normalizes case" do
      NaughtyWords::Config.minimum_severity = "HIGH"
      expect(NaughtyWords::Config.minimum_severity).to eq("high")
      expect(described_class.profanity?(string: "dbword")).to be true
    end

    it "raises on an unknown severity instead of failing open" do
      expect { NaughtyWords::Config.minimum_severity = "critical" }.to raise_error(ArgumentError)
    end

    it "leaves the previous value in place when assignment raises" do
      NaughtyWords::Config.minimum_severity = "high"
      expect { NaughtyWords::Config.minimum_severity = "critical" }.to raise_error(ArgumentError)
      expect(NaughtyWords::Config.minimum_severity).to eq("high")
      expect(described_class.profanity?(string: "dbword")).to be true
    end

    it "narrows the DB deny list to severities at or above the threshold" do
      NaughtyWords::WordList.create!(word: "lowword", list_type: "deny", severity: "low")
      NaughtyWords::Config.minimum_severity = "high"
      expect(described_class.profanity?(string: "dbword")).to be true
      expect(described_class.profanity?(string: "lowword")).to be false
    end
  end

  describe ".show_list with include_metadata: true but no table" do
    before do
      # Simulate a host app that loaded ActiveRecord but never ran the migration.
      allow(ActiveRecord::Base.connection).to receive(:data_source_exists?).and_return(false)
    end

    it "falls back to the word list instead of raising" do
      expect { described_class.show_list(list: "deny", include_metadata: true) }.not_to raise_error
    end

    it "returns the built-in words" do
      result = described_class.show_list(list: "deny", include_metadata: true)
      expect(result).to include("fuck")
    end

    it "stays consistent with the non-metadata call" do
      with_metadata = described_class.show_list(list: "deny", include_metadata: true)
      without = described_class.show_list(list: "deny")
      expect(with_metadata).to eq(without)
    end
  end
end
