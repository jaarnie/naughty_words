# NaughtyWords

A Ruby gem for filtering profanity from text. Features include:
- Built-in deny and allow lists
- Database integration for custom word lists
- Runtime word overrides
- Word boundary matching (for checks)
- Case insensitive matching
- Optional detection of disguised words such as `sh1t` and `f.u.c.k`
- Optional severity-based filtering for DB deny words

## Installation

Requires Ruby >= 3.3. (Version 1.0.3 and earlier support Ruby >= 2.6.)

Add this line to your application's Gemfile:

```ruby
gem 'naughty_words'
```

And then execute:
```bash
bundle install
```

Or install it yourself as:
```bash
gem install naughty_words
```

## Basic Usage

```ruby
# Check if a string contains profanity
NaughtyWords.check(string: "hello world")  # => false
NaughtyWords.check(string: "fuck this")    # => true

# See which words were found, for example to log them
NaughtyWords.matches(string: "fuck this shit")  # => ["fuck", "shit"]
NaughtyWords.matches(string: "hello world")     # => []

# Filter profanity from a string
NaughtyWords.filter(string: "hello world")  # => "hello world"
NaughtyWords.filter(string: "fuck this")    # => "**** this"

# Use custom replacement character
NaughtyWords.filter(string: "fuck this", replacement: "@")  # => "@@@@ this"

# Or replace words another way
NaughtyWords.filter(string: "fuck this", strategy: :redacted)      # => "[redacted] this"
NaughtyWords.filter(string: "fuck this", strategy: :first_letter)  # => "f*** this"
NaughtyWords.filter(string: "fuck this", strategy: :grawlix)       # => "@#$% this"
NaughtyWords.filter(string: "fuck this", strategy: ->(word) { "<#{word.length}>" })  # => "<4> this"

# Allow or deny words for one call
NaughtyWords.check(string: "fuck this", allow: ["fuck"])  # => false
NaughtyWords.check(string: "hello bob", deny: ["bob"])    # => true
```

`strategy:` takes precedence over `replacement:`. A custom one is called with
each denied word as it was written, and its result is inserted as is.

## Configuration

Configure the gem's behavior:

```ruby
NaughtyWords.configure do |config|
  # Match whole words only (default: true)
  # When true: "fuck" matches "fuck" but not "fuckthis"
  # When false: "fuck" matches both "fuck" and "fuckthis"
  config.word_boundaries = true

  # Use built-in word lists (default: true)
  # Set to false to use only database or runtime overrides
  config.use_built_in_lists = true

  # Only consider DB deny words at or above this severity (optional)
  # One of: "high", "medium", "low". nil means all severities.
  # Symbols and mixed case are normalized; any other value raises ArgumentError
  # rather than silently dropping the whole DB deny list.
  config.minimum_severity = nil

  # How hard to look for disguised words (default: :basic)
  # One of: false, :basic, :aggressive. See "Disguised words" below.
  config.normalize_input = :basic

  # Seconds to remember words read from the database (default: 60; 0 in Rails'
  # test environment). 0 queries on every call. See "Caching" below.
  config.cache_ttl = 60
end

# For tests or to return to defaults
NaughtyWords::Config.reset!
```

### Disguised words

| `normalize_input` | Also catches |
|---|---|
| `false` | Nothing: text is compared as written |
| `:basic` (default) | Fullwidth letters (`ｆｕｃｋ`), zero-width characters and soft hyphens |
| `:aggressive` | Leetspeak (`sh1t`, `$h!t`), `*` for an inner vowel (`f*ck`), lookalike Cyrillic and Greek letters, accents (`fück`), repeated letters (`fuuuck`), words with something between every letter (`f.u.c.k`, `f u c k`), and words of four or more letters split by single characters other than spaces (`fu.ck`) |

Each level includes the ones above it, and applies to both `check` and `filter`.

`:aggressive` can mask text that only looks like a word. This is mostly a risk
with short custom words: denying `ass` makes `filter` mask the `a55` inside an ID
such as `b32a55cd`, and allowing repeats makes `check` flag the surname `Twatt`.
Words under three letters are only matched as written.

Not caught at any level: words split by a space (`fu ck`) and other forms of a
word. The built-in list includes common forms (`fucked`); for your own words, add
each form you want `check` to catch.

## Database Integration

The gem can use a database (ActiveRecord) to store custom word lists.

1) Install the migration and initializer (recommended):
```bash
rails generate naughty_words:install
```

This adds:
- db/migrate/create_naughty_words_lists.rb
- config/initializers/naughty_words.rb

2) Run the migration

```bash
rails db:migrate
```

The generated migration already includes every optional column — `category`,
`severity` ("high" | "medium" | "low"), `context`, `added_by` and `metadata`
(JSON) — along with a unique index on `[word, list_type]`. You do not need to
add them yourself; drop the ones you will not use if you prefer a leaner table.

If you are upgrading from a hand-rolled table that predates those columns, add
the ones you need with a `change_table` migration. `Base` reads each column
only when it is present.

3) Add words to your lists:
```ruby
# Basic usage
NaughtyWords::WordList.create!(word: "badword", list_type: "deny")
NaughtyWords::WordList.create!(word: "scunthorpe", list_type: "allow")

# With optional metadata (requires columns above)
NaughtyWords::WordList.create!(
  word: "badword",
  list_type: "deny",
  context: "Added due to user complaints",
  added_by: "john@example.com",
  severity: "high",
  category: "insults",
  metadata: { reported_by: "forum_moderator" }
)
```

4) View your lists:
```ruby
# Get just the words
NaughtyWords.show_list(list: "deny")
# => ["badword", "otherbadword", ...]

# Get full records with metadata
records = NaughtyWords.show_list(list: "deny", include_metadata: true)
records.first
# => #<NaughtyWords::WordList ... word: "badword", list_type: "deny", ...>

# Query with metadata (if you use it)
words = NaughtyWords::WordList.where(list_type: "deny")
                             .where(added_by: "john@example.com")
                             .where("metadata->>'category' = ?", "insults")
```

### View only the built-in default lists

If you want to see the gem's built-in lists (ignoring anything in your database):

```ruby
# Ensure built-ins are enabled (default: true)
NaughtyWords::Config.use_built_in_lists = true

# If you have no DB entries, this already shows the built-ins
NaughtyWords.show_list(list: "deny")   # => built-in deny words
NaughtyWords.show_list(list: "allow")  # => built-in allow words

# If you DO have DB entries and want to isolate the built-ins only:
built_in_deny  = NaughtyWords.show_list(list: "deny")  - NaughtyWords::WordList.deny_list.pluck(:word)
built_in_allow = NaughtyWords.show_list(list: "allow") - NaughtyWords::WordList.allow_list.pluck(:word)

built_in_deny.first(10)
```

5) Severity-based checks from DB (optional)
```ruby
# Only consider DB deny words at or above "medium"
NaughtyWords.configure { |c| c.minimum_severity = "medium" }

# Or query explicitly via scopes
NaughtyWords::WordList.by_severity("high").pluck(:word)
NaughtyWords::WordList.by_severity("high").by_category("insults").pluck(:word)
```

To add your own validations, scopes or methods to the model, reopen it in
`config/initializers/naughty_words.rb`:

```ruby
NaughtyWords::WordList.class_eval do
  validates :word, length: { minimum: 3 }
end
```

Version 2.2.0 and earlier also generated `app/models/naughty_words/word_list.rb`.
Rails never loaded it, so changes made there had no effect. Move any you still
want into the initializer, then delete the file.

### Caching

Words read from the database are remembered, so `check` and `filter` do not
query it on every call.

- Changes made through the model apply at once in the process that made them.
- Other processes, such as your other web and job workers, pick them up within
  `cache_ttl` seconds. A newly denied word can take up to a minute to apply
  everywhere.
- `insert_all`, `update_all`, `delete_all` and raw SQL skip callbacks. Call
  `NaughtyWords.reload!` afterwards to apply them at once in that process.
- In tests outside Rails that roll back a transaction after each example, set
  `cache_ttl = 0` or call `NaughtyWords.reload!` between examples.
- If you switch MySQL databases on one connection (`USE other_db`), set
  `cache_ttl = 0`: the lists cannot be told apart. Rails shards, PostgreSQL
  schemas and default scopes are kept separate.

If you don't install the DB table, the gem will work using only the built-in lists.

## Runtime Overrides

To treat words differently for one user or request, pass `allow:` or `deny:` to
`check`, `matches` or `filter`. They affect only that call.

`Config` overrides apply to the whole process, including requests running at the
same time in other threads, so set them when your application starts:

```ruby
# Allow a word that's normally blocked
NaughtyWords::Config.allow_word("someword")

# Block a word that's normally allowed
NaughtyWords::Config.deny_word("otherword")

# Remove an override
NaughtyWords::Config.remove_override("someword")
```

Overrides:
- Take precedence over both built-in lists and database lists
- Are case insensitive
- Reset when your application restarts

## How It Works

1) When checking/filtering text:
   - Finds denied words from runtime overrides, built-in lists (if enabled) and database lists (if present)
   - Ignores a denied word that lies entirely inside an allowed one, such as “shitake”
   - An allowed word never clears the rest of the text: `check(string: "shit, shitake")` is `true`
   - `matches` finds the same words as `check`, and returns them as they are
     listed: at `:aggressive`, `matches(string: "sh1t")` is `["shit"]`. Repeats
     are listed once, and where words overlap only the longest is returned

2) Word matching is:
   - Always case insensitive
   - Configurable for word boundaries (affects checks)
   - Handles special characters and spaces

3) Priority order:
   1. `allow:` for the call (highest)
   2. `deny:` for the call
   3. Runtime `allow_word`
   4. Runtime `deny_word`
   5. Built-in and database allow lists
   6. Built-in and database deny lists (lowest)

4) Filtering details:
   - Replacement proceeds longest-to-shortest denied words.
   - Filtering masks any occurrence of denied words (case-insensitive), regardless of `word_boundaries`.
   - Example: with boundaries on, `check` passes “fuckthis”, but `filter` still returns `"****this"`.
   - Allowed words are left intact, including any denied word inside them:
     `filter(string: "shitake")` returns `"shitake"`. Only the allowed word
     itself is protected, so `"shit, shitake"` becomes `"****, shitake"`.
   - A runtime `deny_word` overrides the built-in and database allow lists; a
     runtime `allow_word` overrides everything except `deny:` for the call.
   - `replacement:` is always treated as literal text, never as a regexp
     template, so values like `"\\0"` mask rather than expand.

## Default list philosophy

The built-in deny list is intentionally minimal and neutral by default.

- Focuses on single-word profanities and slurs only
- Avoids medical/sexual terms and general sexual content
- Avoids multi-word phrases and “moral policing”

Customize to your community via the database layer:
- Add phrases (e.g., “eat my ass”) to `naughty_words_lists` with `category`/`severity`
- Use `minimum_severity` to tune strictness globally
- Use runtime overrides for temporary exceptions

## Examples

### Basic Filtering
```ruby
# Simple profanity check
NaughtyWords.check(string: "hello world")  # => false
NaughtyWords.check(string: "fuck this")    # => true

# Filter with default replacement (*)
NaughtyWords.filter(string: "fuck this")  # => "**** this"

# Custom replacement character
NaughtyWords.filter(string: "fuck this", replacement: "@")  # => "@@@@ this"
```

### Word Boundaries
```ruby
# With word_boundaries = true (default)
NaughtyWords.check(string: "fuck")      # => true
NaughtyWords.check(string: "fuckthis")  # => false

# With word_boundaries = false
NaughtyWords.configure { |c| c.word_boundaries = false }
NaughtyWords.check(string: "fuckthis")  # => true
```

### Database Integration
```ruby
# Add custom words
NaughtyWords::WordList.create!(word: "badword", list_type: "deny")
NaughtyWords::WordList.create!(word: "goodword", list_type: "allow")

# View lists with metadata
NaughtyWords.show_list(list: "deny", include_metadata: true)
# => [#<NaughtyWords::WordList id: 1, word: "badword", list_type: "deny", created_at: ...>]
```

### Runtime Overrides
```ruby
# Override the built-in lists
NaughtyWords::Config.allow_word("fuck")  # Allow this word
NaughtyWords.check(string: "fuck")       # => false

# Multiple overrides
NaughtyWords::Config.allow_word("fuck")
NaughtyWords::Config.allow_word("shit")
NaughtyWords.filter(string: "fuck this shit")  # => "fuck this shit"

# Remove overrides
NaughtyWords::Config.remove_override("fuck")
NaughtyWords.check(string: "fuck")  # => true (back to default)
```

## Contributing

Bug reports and pull requests are welcome on GitHub at `https://github.com/jaarnie/naughty_words`.

## License

The gem is available as open source under the terms of the [MIT License](https://opensource.org/licenses/MIT).
