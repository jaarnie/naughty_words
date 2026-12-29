# frozen_string_literal: true

module NaughtyWords
  # Remembers words read from the database, so `check` and `filter` do not query
  # it on every call. Cleared when a WordList record changes in this process;
  # `Config.cache_ttl` limits how long other processes can lag behind.
  module WordCache
    # Emptied when full, so many tenants cannot grow it without limit.
    LIMIT = 1_000

    @entries = {}
    @generation = 0
    @lock = Mutex.new

    class << self
      # The words `relation` selects. Yields on a miss, to let the caller veto
      # the read by returning false; nothing is stored then, or on an error.
      def fetch(relation, ttl:)
        return yield ? relation.pluck(:word) : [] unless ttl.positive?

        key = key_for(relation)
        words, generation = read(key)
        return words if words
        return [] unless yield

        # Not from Rails' per-request query cache, which may already be out of date.
        fresh = relation.klass.uncached { relation.pluck(:word) }.freeze
        write(key, fresh, generation, ttl)
        fresh
      end

      def clear
        @lock.synchronize do
          @generation += 1
          @entries = {}
        end
      end

      private

      # The SQL covers list type, severity and any default scope the host app
      # adds; the pool and search path keep databases, shards and schemas apart.
      def key_for(relation)
        connection = relation.klass.connection
        search_path = connection.schema_search_path if connection.respond_to?(:schema_search_path)
        [relation.klass.connection_pool.object_id, search_path, relation.to_sql]
      end

      def read(key)
        @lock.synchronize do
          words, expires_at = @entries[key]
          [(words if words && now < expires_at), @generation]
        end
      end

      # Skipped if the cache was cleared while the query ran: the words may
      # predate the change that cleared it.
      def write(key, words, generation, ttl)
        @lock.synchronize do
          next unless generation == @generation

          @entries = {} if @entries.size >= LIMIT
          @entries[key] = [words, now + ttl]
        end
      end

      def now
        Process.clock_gettime(Process::CLOCK_MONOTONIC)
      end
    end
  end
end
