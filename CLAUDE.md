# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

- Install deps: `bundle install`
- Run full suite (RSpec + RuboCop, the default Rake task): `bundle exec rake`
- Run only specs: `bundle exec rspec`
- Run a single spec file: `bundle exec rspec spec/base_spec.rb`
- Run a single example by line: `bundle exec rspec spec/base_spec.rb:42`
- Lint: `bundle exec rubocop` (autocorrect: `bundle exec rubocop -A`)
- Open a console with the gem loaded: `bin/console`
- Build the gem: `bundle exec rake build` (artifact lands in `pkg/`)

The test suite spins up an in-memory SQLite ActiveRecord connection and creates `naughty_words_lists` in `spec/spec_helper.rb`, including the optional `category`, `severity`, `context`, `added_by`, and `metadata` columns. `Config.reset!` runs in a `before(:each)` hook, so individual examples can mutate config freely. DatabaseCleaner runs each example in a transaction.

## Architecture

The public API lives in `lib/naughty_words.rb` (`check`, `filter`, `show_list`, `configure`) and delegates to three collaborators that must be reasoned about together:

- **`NaughtyWords::Base`** (`lib/naughty_words/base.rb`) — all matching/filtering logic. The lookup order encoded in `profanity?` is the source of truth for precedence and is load-bearing:
  1. Runtime allow overrides (short-circuits to false)
  2. Runtime deny overrides (short-circuits to true)
  3. Built-in allow list (file) — only consulted if `Config.use_built_in_lists`
  4. DB allow list
  5. Built-in deny list (file)
  6. DB deny list
  Built-in lists are memoized in instance vars on the singleton class (`@deny_list_from_files`, `@allow_list_from_files`); changing the txt files at runtime won't take effect until process restart.

- **`NaughtyWords::Config`** (`lib/naughty_words/config.rb`) — global mutable singleton state holding `word_boundaries`, `use_built_in_lists`, `minimum_severity`, and the `allow_overrides` / `deny_overrides` arrays. `reset!` is called at load time and again before every spec example.

- **`NaughtyWords::WordList`** (`lib/naughty_words/word_list.rb`) — ActiveRecord model bound to `naughty_words_lists`, but only defined as a real AR class when `ActiveRecord::Base` is loaded. Otherwise a stub class with empty `deny_list`/`allow_list` is defined so the gem stays usable without ActiveRecord. `Base#db_table_available?` further guards every DB read with `data_source_exists?` and rescues all errors to `[]` — DB integration is strictly optional and failures must not surface to callers.

### Two matching modes

`check` honors `Config.word_boundaries` (regex with non-alphanumeric anchors). `filter` deliberately does **not** — it always masks substring matches, sorted longest-first, so `filter` may mask a denied substring inside a word that `check` reports as clean (the README's "scunthorpe contains cunt" example). Preserve this asymmetry when changing matching logic.

`filter` subtracts `allow_overrides`, the file allow list and the DB allow list from the deny pool, but **by exact string match only**. Because the allow lists exist to protect words that *contain* a denied substring, that subtraction never fires for the shipped lists (their intersection with the deny list is empty): `filter(string: "shitake")` still returns `"****ake"` while `check(string: "shitake")` returns `false`. Only `Config.allow_word("shit")` — allowing the denied word itself — keeps a substring from being masked. `spec/base_spec.rb` pins this asymmetry; treat it as intended and do not "fix" it without changing those specs deliberately.

`show_list(include_metadata: true)` bypasses `use_built_in_lists` entirely: it returns `WordList.where(list_type: list)` (AR records only), silently omitting built-in words.

`word_match?` builds its regex inline on every call; there is no separate pattern-builder method. Modify `word_match?` directly when changing matching logic.

`filter` masks with the block form of `gsub!`, so `replacement:` is never interpreted as a regexp replacement template. Keep it that way — the two-argument form expands `\\0` and `\\\\`, which reproduced the matched profanity instead of masking it.

### Severity filtering

`Config.minimum_severity` (`"high" | "medium" | "low" | nil`) only narrows the **DB** deny list, not built-ins or overrides. `Base#deny_list_from_db` maps the threshold to `Config::SEVERITIES[0..min_index]` — note this includes severities at or above the threshold by array position (`high`, then `medium`, then `low`).

`Config.minimum_severity=` normalizes symbols and case and raises `ArgumentError` on anything else. This matters: an unrecognised threshold used to make `deny_list_from_db` return `[]`, so a single config typo silently disabled the entire DB deny list. If an unknown value still reaches `deny_list_from_db`, it now skips severity filtering (fails closed) rather than discarding the list.

### Built-in word lists

`lib/naughty_words/config/deny_list.txt` and `allow_list.txt` are the seeded lists shipped with the gem, loaded via `File.readlines`. The README describes the curation philosophy: single-word profanities/slurs only, no medical/sexual terms, no multi-word phrases — keep edits aligned with this, and prefer pushing community-specific or phrase-based content into the DB layer.

### Rails install generator

`lib/generators/naughty_words/install/` provides `rails generate naughty_words:install`, which copies a migration, the `WordList` model, and an initializer into a host app. The shipped migration template already creates every column the gem can use — `word`, `list_type`, `category`, `severity`, `context`, `added_by`, `metadata` — plus a unique index on `[word, list_type]`. Host apps do not need to add any of them. `Base` reads each optional column only when present, so a leaner hand-rolled table still works.

Note the generator also writes `app/models/naughty_words/word_list.rb`, a byte-for-byte duplicate of the gem's own `NaughtyWords::WordList`. Both define the same constant, so the two copies must be kept in sync, and under Zeitwerk the host app's autoloader and the gem's `require` depend on load order. Prefer editing the gem's copy and treat the template as a mirror.

## Conventions

- RuboCop pins `TargetRubyVersion: 3.3` and the gemspec sets `required_ruby_version = ">= 3.3.0"` — avoid syntax/stdlib newer than 3.3, and keep the two in step when either moves. 3.3 is the oldest Ruby still receiving upstream support; CI covers 3.3, 3.4 and 4.0.
- Double-quoted strings everywhere (`Style/StringLiterals` enforced).
- Public API methods use keyword arguments (`check(string:)`, `filter(string:, replacement:)`, `show_list(list:, include_metadata:)`); keep this style for new entry points.
