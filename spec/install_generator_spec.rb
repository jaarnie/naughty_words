# frozen_string_literal: true

RSpec.describe "install generator" do
  # Rails would silently ignore a generated model, because the gem has already
  # defined NaughtyWords::WordList.
  it "ships only the migration and the initializer" do
    templates = File.expand_path("../lib/generators/naughty_words/install/templates", __dir__)

    expect(Dir.children(templates)).to contain_exactly("create_naughty_words_lists.rb", "initializer.rb")
  end
end
