## [Unreleased]

### Fixed
- `filter` no longer treats `replacement:` as a regexp replacement template. A replacement containing `\0` previously expanded to the matched text, reproducing the denied word instead of masking it; one containing `\` produced a mask shorter than the word.
- `Config.minimum_severity=` now normalizes symbols and mixed case and raises `ArgumentError` on an unknown value. Previously any unrecognised threshold (including `:high` or `"HIGH"`) made `deny_list_from_db` return `[]`, silently disabling the entire DB deny list.
- `Base#deny_list_from_db` fails closed: an unrecognised severity threshold now skips severity filtering instead of discarding the deny list.
- `show_list(include_metadata: true)` is guarded by `db_table_available?` and falls back to the word list instead of raising `ActiveRecord::StatementInvalid` when ActiveRecord is loaded but the table has not been migrated.

### Documentation
- README no longer tells host apps to add `category` / `severity` / `metadata` columns by hand; the generated migration has always included them.
- README documents that allow lists protect a word from `filter` only on an exact match, and do not shield their substrings.

## [1.0.2] - 2026-06-30

### Fixed
- `filter` now respects file and DB allow lists, not just runtime overrides — a word in the allow list is no longer masked by `filter` even if it appears verbatim in a deny list
- `show_list(include_metadata: true)` no longer raises `NoMethodError` when ActiveRecord is not loaded
- Built-in word lists are now always loaded from file on first access; toggling `use_built_in_lists` off and back on no longer returns stale empty lists
- Migration template now uses `ActiveRecord::Migration.current_version` instead of a hardcoded `[7.0]`, fixing Rails 6/6.1 compatibility

## [0.1.0] - 2022-05-18

- Initial release
