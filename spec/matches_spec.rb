# frozen_string_literal: true

RSpec.describe "NaughtyWords.matches" do
  def matches(string)
    NaughtyWords.matches(string: string)
  end

  it "returns the words found, once each, in order of appearance" do
    expect(matches("Shit, fuck this SHIT")).to eq(%w[shit fuck])
  end

  it "returns an empty array for clean text" do
    expect(matches("hello world")).to eq([])
    expect(matches("")).to eq([])
  end

  it "leaves out words cleared by an allowed one" do
    expect(matches("shitake and shit")).to eq(["shit"])
    NaughtyWords::Config.allow_word("shit")
    expect(matches("shit fuck")).to eq(["fuck"])
  end

  it "includes runtime and database words" do
    NaughtyWords::Config.deny_word("Zork")
    NaughtyWords::WordList.create!(word: "blarg", list_type: "deny")
    expect(matches("blarg zork")).to eq(%w[blarg zork])
  end

  it "respects word boundaries, as check does" do
    expect(matches("fuckthis")).to eq([])
    NaughtyWords::Config.word_boundaries = false
    expect(matches("fuckthis")).to eq(["fuck"])
  end

  it "reports only the longest of overlapping words" do
    NaughtyWords::Config.word_boundaries = false
    expect(matches("motherfucker")).to eq(["motherfucker"])
  end

  it "returns the listed word for a disguised one" do
    NaughtyWords::Config.normalize_input = :aggressive
    expect(matches("sh1t and f.u.c.k")).to eq(%w[shit fuck])
  end

  it "does not let callers change the lists" do
    matches("fuck").first.replace("x")
    expect(matches("fuck")).to eq(["fuck"])
  end

  it "rejects invalid input" do
    [nil, 123].each { |input| expect { matches(input) }.to raise_error(ArgumentError) }
  end
end
