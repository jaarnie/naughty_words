# frozen_string_literal: true

RSpec.describe "normalize_input" do
  def check(string, level)
    NaughtyWords::Config.normalize_input = level
    NaughtyWords.check(string: string)
  end

  def filter(string, level)
    NaughtyWords::Config.normalize_input = level
    NaughtyWords.filter(string: string)
  end

  # text => the lowest level that catches it
  {
    "fuck" => false,
    "\uFF46\uFF55\uFF43\uFF4B" => :basic, # fullwidth
    "f\u200Buck" => :basic, # zero-width space
    "f\u00ADuck" => :basic, # soft hyphen
    "sh1t" => :aggressive,
    "$h!t" => :aggressive,
    "assh0le" => :aggressive,
    "assho1e" => :aggressive, # 1 as l, not i
    "f*ck" => :aggressive,
    "f.u.c.k" => :aggressive,
    "F-U-C-K" => :aggressive,
    "f u c k" => :aggressive,
    "f\u03C5ck" => :aggressive, # Greek upsilon
    "fu\u0441k" => :aggressive, # Cyrillic es
    "fuuuck" => :aggressive,
    "shiiit" => :aggressive,
    "f\u00FCck" => :aggressive, # precomposed accent
    "fu\u0308ck" => :aggressive, # combining accent
    "f\u0336u\u0336c\u0336k\u0336" => :aggressive # struck through
  }.each do |text, lowest|
    levels = [false, :basic, :aggressive]
    levels.each do |level|
      caught = levels.index(level) >= levels.index(lowest)

      it "#{caught ? "catches" : "ignores"} #{text.dump} at #{level.inspect}" do
        expect(check(text, level)).to be caught
        expect(filter(text, level)).to eq(caught ? "*" * text.length : text)
      end
    end
  end

  describe "false positives at :aggressive" do
    [
      "push-it", "push it", "pass.hit", "this hit", "shitake", "sh1take", "s.h.i.t.a.k.e", "****", "hello world"
    ].each do |text|
      it "leaves #{text.inspect} alone" do
        expect(check(text, :aggressive)).to be false
        expect(filter(text, :aggressive)).to eq(text)
      end
    end

    it "does not match a word with fewer repeats than the listed one" do
      NaughtyWords::Config.deny_word("coon")
      expect(check("con", :aggressive)).to be false
      expect(check("cooon", :aggressive)).to be true
    end

    it "matches an accented listed word only with its accent" do
      NaughtyWords::Config.deny_word("f\u00FCr")
      expect(check("fur", :aggressive)).to be false
      expect(check("f\u00FCr", :aggressive)).to be true
    end

    it "clears repeated letters inside a repeated allowed word" do
      expect(check("shiiitake", :aggressive)).to be false
    end

    it "catches a word split in some places, if it stands alone" do
      expect(filter("fu.ck, f-uck and sh*it", :aggressive)).to eq("*****, ***** and *****")
      expect(check("fu.ck", :basic)).to be false
    end

    it "does not join ordinary text into a split word" do
      ["push-it", "sh it", "5-hit combo", "fu--ck", "as.s"].each do |text|
        expect(check(text, :aggressive)).to be(false), text
        expect(filter(text, :aggressive)).to eq(text)
      end
    end

    it "does not read plain numbers as words" do
      NaughtyWords::Config.deny_word("ass")
      expect(check("room 455", :aggressive)).to be false
      expect(check("a55", :aggressive)).to be true
    end

    it "does not join the ends of separate words" do
      NaughtyWords::Config.deny_word("fag")
      expect(filter("of a game", :aggressive)).to eq("of a game")
    end

    it "matches words under three letters only as written" do
      NaughtyWords::Config.deny_word("ho")
      expect(check("h0", :aggressive)).to be false
      expect(check("ho", :aggressive)).to be true
    end

    it "does not translate digits in listed words into letters" do
      NaughtyWords::Config.deny_word("b4d")
      expect(check("bad", :aggressive)).to be false
      expect(check("b4d", :aggressive)).to be true
    end
  end

  describe "never catching less than an unnormalized search" do
    # Folded, these run into the next letters and lose their word boundary.
    ["fuck\u2122", "fuck\u200Bthis", "shit.ake"].each do |text|
      it "still catches #{text.dump}" do
        [false, :basic, :aggressive].each { |level| expect(check(text, level)).to be true }
      end
    end
  end

  it "masks only the disguised word, at its original position" do
    expect(filter("\u00E9t\u00E9 \uFB01ne f\u200Buck \u{1F600} s.h.i.t ok", :aggressive))
      .to eq("\u00E9t\u00E9 \uFB01ne ***** \u{1F600} ******* ok")
  end

  it "masks repeats at the ends of a word too" do
    expect(check("FFFuckkk", :basic)).to be false
    expect(check("FFFuckkk", :aggressive)).to be true
    expect(filter("FFFuckkk", :aggressive)).to eq("********")
  end

  it "clears a disguised word that is allowed at runtime" do
    NaughtyWords::Config.allow_word("fuck")
    expect(check("f.u.c.k", :aggressive)).to be false
    expect(check("f.u.c.k sh1t", :aggressive)).to be true
  end

  it "keeps the encoding of the input" do
    ["fuck", "f\u00FCr fuck".encode("ISO-8859-1"), "fuck".encode("US-ASCII"), "fuck \xFF".b].each do |text|
      [false, :basic, :aggressive].each do |level|
        result = filter(text, level)
        expect(result.encoding).to eq(text.encoding)
        expect(result).to include("****")
      end
    end
  end

  it "does not modify its input" do
    text = "f.u.c.k"
    filter(text, :aggressive)
    expect(text).to eq("f.u.c.k")
  end

  describe "configuration" do
    it "defaults to :basic" do
      expect(NaughtyWords::Config.normalize_input).to eq(:basic)
    end

    it "accepts strings, mixed case and nil" do
      { "Aggressive" => :aggressive, "basic" => :basic, nil => false }.each do |given, stored|
        NaughtyWords::Config.normalize_input = given
        expect(NaughtyWords::Config.normalize_input).to eq(stored)
      end
    end

    it "raises on an unknown level" do
      expect { NaughtyWords::Config.normalize_input = :max }.to raise_error(ArgumentError)
      expect { NaughtyWords::Config.normalize_input = true }.to raise_error(ArgumentError)
    end
  end
end
