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

`spec/spec_helper.rb` connects to in-memory SQLite and creates `naughty_words_lists` by running the migration the install generator ships, so that template is tested too. To use another database, set `NAUGHTY_WORDS_TEST_DATABASE_URL` and install its optional group (`BUNDLE_WITH=postgresql` or `mysql`); the specs drop and empty the table. CI runs PostgreSQL and MySQL as well as SQLite. For an older ActiveRecord, set `BUNDLE_GEMFILE=gemfiles/activerecord_7.1.gemfile` (or `7.2`), which CI also runs. `Config.reset!` runs in a `before(:each)` hook, so individual examples can mutate config freely. DatabaseCleaner runs each example in a transaction.

## Architecture

The public API lives in `lib/naughty_words.rb` (`check`, `matches`, `filter`, `show_list`, `configure`) and delegates to three collaborators that must be reasoned about together:

- **`NaughtyWords::Base`** (`lib/naughty_words/base.rb`) — all matching/filtering logic. The precedence in `profanity?` is load-bearing and `filter` follows it. An allowed word clears only denied matches lying entirely inside it, never the whole string. Highest first:
  1. `allow:` given for the call
  2. `deny:` given for the call
  3. Runtime allow overrides
  4. Runtime deny overrides
  5. Allow lists: built-in (file, only if `Config.use_built_in_lists`) and DB
  6. Deny lists: built-in (file, only if `Config.use_built_in_lists`) and DB
  Built-in lists are memoized in instance vars on the singleton class (`@deny_list_from_files`, `@allow_list_from_files`); changing the txt files at runtime won't take effect until process restart.

- **`NaughtyWords::Config`** (`lib/naughty_words/config.rb`) — global mutable singleton state holding `word_boundaries`, `use_built_in_lists`, `minimum_severity`, `normalize_input`, `cache_ttl`, and the `allow_overrides` / `deny_overrides` arrays. `reset!` is called at load time and again before every spec example.

- **`NaughtyWords::WordList`** (`lib/naughty_words/word_list.rb`) — ActiveRecord model bound to `naughty_words_lists`. It is defined at load time if ActiveRecord is there, otherwise by `NaughtyWords.const_missing` on first use after ActiveRecord loads. Until then `NaughtyWords::WordList` returns `NullWordList`, with empty lists, so the gem stays usable without ActiveRecord. Write it in full inside `Base`: a bare `WordList` there would not reach that `const_missing`. Likewise, do not decide anything about Rails or ActiveRecord once at load time. `Base#db_table_available?` further guards every DB read with `data_source_exists?` and rescues all errors to `[]` — DB integration is strictly optional and failures must not surface to callers.

### Two matching modes

`check` honors `Config.word_boundaries` (regex with non-alphanumeric anchors). `filter` deliberately does **not** — it always masks substring matches, sorted longest-first, so `filter` may mask a denied substring inside a word that `check` reports as clean (`fuckthis` → `****this`). Preserve this asymmetry when changing matching logic. `matches` follows `check`: it is empty exactly when `check` is false.

`filter` leaves allowed words intact: a denied match is skipped when it lies **entirely** inside an occurrence of an allowed word (`shitake` stays, `shit, shitake` → `****, shitake`). A partial overlap is still masked. Precedence follows `profanity?`: words in `deny_overrides` are shielded only by `allow_overrides`, everything else by all allow lists. The shielded ranges are offsets into the original string, so replace everything in one pass: a `strategy:` may change the length.

`show_list(include_metadata: true)` bypasses `use_built_in_lists` entirely: it returns `WordList.where(list_type: list)` (AR records only), silently omitting built-in words.

Both modes, and `matches`, find words through `Base#denied_matches`, which asks each `NaughtyWords::View` (`lib/naughty_words/view.rb`) of the string for matches. `View#build_pattern` is the one place the regex is built; compiled patterns are cached per word, level and boundary setting, because compiling the `:aggressive` ones is slow.

`filter` replaces words through `NaughtyWords::Masker` (`lib/naughty_words/masker.rb`), which inserts `replacement:` or the `strategy:` result between slices of the string, so it is never interpreted as a regexp replacement template. Keep it that way — two-argument `gsub!` expands `\\0` and `\\\\`, which reproduced the matched profanity instead of masking it.

### Normalization

`Config.normalize_input` (`false | :basic | :aggressive`) decides which views are searched: the string as written, plus one for each level up to the chosen one. Results are combined, so a higher level can only add matches; folding alone would lose some (`fuck™` folds to `fuckTM`). Keep these rules, all covered in `spec/normalizer_spec.rb`:

- Allowed words only clear matches in the same view, so `shit.ake` cannot pass as `shitake`.
- Views report ranges in the original string; `Normalizer.fold` keeps the mapping.
- Leetspeak lives in the pattern, not the text, because `1` can be `i` or `l`. Listed words are never leet-decoded.
- A repeated letter must appear at least as often as in the listed word, so denying `coon` does not catch `con`. Accents are dropped from the text, never from listed words.
- Spelled-out words (`f.u.c.k`) and split words (`fu.ck`) must stand alone, even in `filter`, so `push-it` is not a match. Split words exclude spaces and leetspeak (`5-hit`).

### Database word cache

`Base#words_from_db` reads through `NaughtyWords::WordCache` (`lib/naughty_words/word_cache.rb`). Rules covered in `spec/word_cache_spec.rb`:

- The key is the relation's SQL plus the connection pool and schema search path, so severities, default scopes, shards and schemas never share a list. Do not simplify it to `[list_type, severity]`: that would leak words between tenants.
- `WordList` clears the cache on save, destroy, commit and rollback.
- A generation counter stops a slow query from storing words that predate a clear.
- A missing table or a failed query is never remembered.
- `cache_ttl` defaults to 0 under `Rails.env.test?`, because rolling back a test's outer transaction runs no callbacks.

### Severity filtering

`Config.minimum_severity` (`"high" | "medium" | "low" | nil`) only narrows the **DB** deny list, not built-ins or overrides. `Base#deny_list_from_db` maps the threshold to `Config::SEVERITIES[0..min_index]` — note this includes severities at or above the threshold by array position (`high`, then `medium`, then `low`).

`Config.minimum_severity=` normalizes symbols and case and raises `ArgumentError` on anything else. This matters: an unrecognised threshold used to make `deny_list_from_db` return `[]`, so a single config typo silently disabled the entire DB deny list. If an unknown value still reaches `deny_list_from_db`, it now skips severity filtering (fails closed) rather than discarding the list.

### Built-in word lists

`lib/naughty_words/config/deny_list.txt` and `allow_list.txt` are the seeded lists shipped with the gem, loaded via `File.readlines`. The README describes the curation philosophy: single-word profanities/slurs only, no medical/sexual terms, no multi-word phrases — keep edits aligned with this, and prefer pushing community-specific or phrase-based content into the DB layer.

Before adding to the allow list, check that the word cannot arise from running others together: allowing `twanker` or `shither` would make `filter` leave `thatwanker` or `shither` unmasked.

### Rails install generator

`lib/generators/naughty_words/install/` provides `rails generate naughty_words:install`, which copies a migration and an initializer into a host app. The shipped migration template already creates every column the gem can use — `word`, `list_type`, `category`, `severity`, `context`, `added_by`, `metadata` — plus a unique index on `[word, list_type]`. Host apps do not need to add any of them. `Base` reads each optional column only when present, so a leaner hand-rolled table still works.

The generator deliberately does not write a model. It used to create `app/models/naughty_words/word_list.rb`, but the gem has already defined `NaughtyWords::WordList` by the time Rails autoloads, so that copy was silently ignored. Host apps customise the model by reopening it in the initializer.

## Conventions

- RuboCop pins `TargetRubyVersion: 3.3` and the gemspec sets `required_ruby_version = ">= 3.3.0"` — avoid syntax/stdlib newer than 3.3, and keep the two in step when either moves. 3.3 is the oldest Ruby still receiving upstream support; CI covers 3.3, 3.4 and 4.0.
- Double-quoted strings everywhere (`Style/StringLiterals` enforced).
- Public API methods use keyword arguments (`check(string:)`, `filter(string:, replacement:)`, `show_list(list:, include_metadata:)`); keep this style for new entry points.
