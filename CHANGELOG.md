## [Unreleased]

## [2.3.0] - 2026-12-29

### Added
- `check`, `matches` and `filter` take `allow:` and `deny:`, words to treat differently for that call only. Unlike `Config.allow_word`, they are safe to use per user or request.
- `filter` takes `strategy:`: `:redacted`, `:first_letter`, `:grawlix`, or anything with `call`.
- `NaughtyWords.matches(string:)` returns the denied words found in a string, for example to log why it was blocked.
- `check` and `filter` remember words read from the database instead of querying it on every call. Changes made through the model apply at once in the same process, and within `Config.cache_ttl` seconds (default 60) in others. Set it to `0` to query every time, as before. It is off by default in Rails' test environment.
- `NaughtyWords.reload!` forgets the remembered words, for changes that skip callbacks such as `insert_all` or raw SQL.

### Changed
- A change to the database word list can take up to 60 seconds to reach other processes, because words are now remembered. Set `Config.cache_ttl = 0` to keep the old behaviour.
- `normalize_input = :aggressive` also catches repeated letters (`fuuuck`), accents (`fück`), and words split in some places (`fu.ck`). `check` now flags the surname `Twatt` at that level; use `allow_word` if that matters to you.

### Fixed
- `filter` no longer masks part of 28 more dictionary words, such as `twattle` and `washita`.
- Database words work when the gem is loaded before ActiveRecord. They were silently ignored, and `NaughtyWords::WordList` was not a model.
- The generated migration now runs on MySQL. It failed because MySQL does not allow a default on JSON columns; there, `metadata` is now `NULL` when not set.
- `rails generate naughty_words:install` no longer creates `app/models/naughty_words/word_list.rb`. Rails always used the gem's own model, so changes to the generated copy were silently ignored. If you have that file, move any changes you still want into `config/initializers/naughty_words.rb` (see the README) and delete it.

## [2.2.0] - 2026-12-29

### Added
- `Config.normalize_input` controls how hard `check` and `filter` look for disguised words. `:basic`, the default, sees through fullwidth letters and invisible characters. `:aggressive` adds leetspeak (`sh1t`), `*` for an inner vowel (`f*ck`), lookalike Cyrillic and Greek letters, and spelled-out words (`f.u.c.k`). `false` compares text as written, as before.
- Common forms of the words on the built-in deny list, such as `fucked`, `shitting` and `assholes`. `check` now catches them, and `filter` masks the whole word instead of only its root (`******`, not `****ed`).

### Changed
- With the new default, fullwidth words and words split by invisible characters are now caught. Set `normalize_input = false` to keep the old behaviour.
- `filter` is much faster on long text containing many allowed words.

### Fixed
- `filter` no longer masks part of ordinary words and names such as `saltwater`, `smartwatch`, `swanky` and `Yamashita`. They are now on the built-in allow list.

## [2.1.0] - 2026-12-29

### Fixed
- `check` no longer passes a whole string because it contains an allowed word. `check(string: "fuck you, scunthorpe")` returned `false`; since "sex" is on the built-in allow list, adding it to any text bypassed the check. Allowed words, including those from `Config.allow_word`, now clear only themselves.

### Changed
- `filter` now leaves allowed words intact when they contain a denied word. `filter(string: "shitake")` returns `"shitake"` instead of `"****ake"`, matching `check`. This applies to the built-in list, the database list and `Config.allow_word`. Denied words elsewhere in the string, or only partly overlapping an allowed word, are still masked.
- `filter` now masks a word passed to `Config.deny_word` even if it is on the built-in or database allow list, matching `check`.

## [2.0.0] - 2026-12-16

### Breaking
- Raised `required_ruby_version` from `>= 2.6.0` to `>= 3.3.0`, and `TargetRubyVersion` to match. Ruby 2.6 has been end-of-life since 2022 and nothing verified the claim; 3.3 is the oldest Ruby still receiving upstream support. Bundler will refuse to install this version on anything older, so it lands as a major. The gem's own code needs nothing newer than 2.6 -- no syntax or stdlib changed -- so if you are pinned to an older Ruby, 1.0.3 remains functionally equivalent.
- CI now covers Ruby 3.3, 3.4 and 4.0, dropping 3.1 and 3.2 (both end-of-life, and both below the new floor).

## [1.0.3] - 2026-12-16

### Fixed
- `filter` no longer treats `replacement:` as a regexp replacement template. A replacement containing `\0` previously expanded to the matched text, reproducing the denied word instead of masking it; one containing `\` produced a mask shorter than the word.
- `Config.minimum_severity=` now normalizes symbols and mixed case and raises `ArgumentError` on an unknown value. Previously any unrecognised threshold (including `:high` or `"HIGH"`) made `deny_list_from_db` return `[]`, silently disabling the entire DB deny list.
- `Base#deny_list_from_db` fails closed: an unrecognised severity threshold now skips severity filtering instead of discarding the deny list.
- `show_list(include_metadata: true)` is guarded by `db_table_available?` and falls back to the word list instead of raising `ActiveRecord::StatementInvalid` when ActiveRecord is loaded but the table has not been migrated.

### Documentation
- README no longer tells host apps to add `category` / `severity` / `metadata` columns by hand; the generated migration has always included them.
- README documents that allow lists protect a word from `filter` only on an exact match, and do not shield their substrings.
- CLAUDE.md is now tracked, and its stale claims corrected: a `word_pattern` method that no longer exists, the outdated description of how `filter` treats allow lists, and the claim that the generated migration ships a minimum schema.

### Internal
- `filter`'s deny-pool assembly is extracted into a private `words_to_filter`. No behaviour change.
- `rubocop` is no longer a gemspec development dependency; it moved to the Gemfile's `:lint` group. RuboCop 1.9x depends on prism, which requires Ruby >= 3.3, so keeping it out of `:development` lets the test suite still run on Ruby 3.1 and 3.2.
- The lint toolchain was unpinned (rubocop 1.29.1 -> 1.93.0) and `bundle exec rake` now runs on current Ruby again; it had been broken since Ruby 3.3 removed `racc` from default gems.
- Added GitHub Actions CI: RSpec on Ruby 3.1-3.4 and 4.0, RuboCop once on 3.4, plus a job asserting the gem loads and works with no ActiveRecord present.

## [1.0.2] - 2026-06-30

### Fixed
- `filter` now respects file and DB allow lists, not just runtime overrides — a word in the allow list is no longer masked by `filter` even if it appears verbatim in a deny list
- `show_list(include_metadata: true)` no longer raises `NoMethodError` when ActiveRecord is not loaded
- Built-in word lists are now always loaded from file on first access; toggling `use_built_in_lists` off and back on no longer returns stale empty lists
- Migration template now uses `ActiveRecord::Migration.current_version` instead of a hardcoded `[7.0]`, fixing Rails 6/6.1 compatibility

## [0.1.0] - 2022-05-18

- Initial release
