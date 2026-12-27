require 'securerandom'
require File.dirname(__FILE__) + '/base_object'

class Redis
  #
  # Class representing a lock.  This functions like a proxy class, in
  # that you can say @object.lock_name { block } to use the lock and also
  # @object.counter_name.clear to reset on it.  You can use this
  # directly, but it is better to use the lock :foo class method in your
  # class to define a lock.
  #
  class Lock < BaseObject
    class LockTimeout < StandardError; end #:nodoc:

    def initialize(key, *args)
      super(key, *args)
      @options[:timeout] ||= 5
      @options[:init] = false if @options[:init].nil? # default :init to false
      if @options[:init] && @options[:start] != 0 && !@options[:redlock]
        redis.set(key, @options[:start], nx: true, px: generate_expiration)
      end
    end

    def value
      nil
    end

    def exists?
      options[:redlock] ? options[:redlock].locked?(key.to_s) : super
    end

    # Get the lock and execute the code block. Any other code that needs the lock
    # (on any server) will spin waiting for the lock up to the :timeout
    # that was specified when the lock was defined.
    def lock
      raise ArgumentError, 'Block not given' unless block_given?
      manager = options[:redlock]
      ttl = generate_expiration
      if manager
        lease = try_until_timeout { manager.lock(key.to_s, ttl, retry_count: 0) }
      else
        if Redis::PipelinedConnection === redis
          raise ArgumentError, "A lock requires an immediate Redis connection"
        end
        token = "redis-objects:#{SecureRandom.hex(16)}"
        try_until_timeout { acquire(token, ttl) }
      end

      begin
        yield
      ensure
        if manager
          manager.unlock(lease)
        else
          redis.eval(RELEASE, keys: [key], argv: [token])
        end
      end
    end

    # Return expiration in milliseconds
    def generate_expiration
      ((@options[:expiration].nil? ? 1 : @options[:expiration].to_f) * 1000).to_i
    end

    private

    # Expiration can transfer ownership while the block is still running.
    RELEASE = <<~LUA.freeze
      if redis.call('get', KEYS[1]) == ARGV[1] then
        return redis.call('del', KEYS[1])
      end
      return 0
    LUA

    # Older versions stored an absolute timestamp without a Redis TTL.
    # Check and replace it atomically so a competing owner cannot be overwritten.
    REPLACE_EXPIRED = <<~LUA.freeze
      local expires = tonumber(redis.call('get', KEYS[1]))
      if expires and expires > 0 and expires < tonumber(ARGV[1])
          and redis.call('pttl', KEYS[1]) == -1 then
        return redis.call('set', KEYS[1], ARGV[2], 'PX', ARGV[3])
      end
      return false
    LUA

    def acquire(token, ttl)
      return true if redis.set(key, token, px: ttl, nx: true)
      return false unless options[:expiration]
      redis.eval(REPLACE_EXPIRED, keys: [key], argv: [Time.now.to_f, token, ttl])
    end

    def try_until_timeout
      deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + options[:timeout].to_f
      loop do
        result = yield
        return result if result
        remaining = deadline - Process.clock_gettime(Process::CLOCK_MONOTONIC)
        break if remaining <= 0
        sleep [remaining, 0.1].min
        break if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline
      end
      raise LockTimeout, "Timeout on lock #{key} exceeded #{@options[:timeout]} sec"
    end
  end
end
