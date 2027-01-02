require File.dirname(__FILE__) + '/enumerable_object'

class Redis
  #
  # Class representing a Redis hash.
  #
  class HashKey < EnumerableObject
    def initialize(key, *args)
      super
      @options[:marshal_keys] ||= {}
    end

    # Redis: HSET
    def store(field, value)
      allow_expiration do
        redis.hset(key, field, marshal(value, options[:marshal_keys][field]))
      end
    end
    alias_method :[]=, :store

    # Redis: HGET
    def hget(field)
      fetch(field)
    end
    alias_method :get, :hget
    alias_method :[],  :hget

    # Verify that a field exists. Redis: HEXISTS
    def has_key?(field)
      redis.hexists(key, field)
    end
    alias_method :include?, :has_key?
    alias_method :key?, :has_key?
    alias_method :member?, :has_key?

    # Delete fields. Redis: HDEL
    def delete(*field)
      redis.hdel(key, field)
    end

    # Fetch a key in a way similar to Ruby's Hash#fetch
    def fetch(field, *args)
      # Check the raw reply because a stored value can deserialize to nil.
      raw = redis.hget(key, field)
      return unmarshal(raw, options[:marshal_keys][field]) unless raw.nil?

      block_given? ? yield(field) : args.first
    end

    # Return all the keys of the hash. Redis: HKEYS
    def keys
      redis.hkeys(key)
    end

    # Return all the values of the hash. Redis: HVALS, or HGETALL with :marshal_keys
    def values
      # HVALS omits the field names needed to look up :marshal_keys.
      return all.values unless options[:marshal_keys].empty?
      redis.hvals(key).map{|v| unmarshal(v) }
    end
    alias_method :vals, :values

    # Retrieve the entire hash.  Redis: HGETALL
    def all
      h = redis.hgetall(key) || {}
      h.each{|k,v| h[k] = unmarshal(v, options[:marshal_keys][k]) }
      h
    end
    alias_method :clone, :all
    alias_method :value, :all

    # Enumerate through each keys. Redis: HKEYS
    def each_key(&block)
      keys.each(&block)
    end

    # Enumerate through all values. Redis: HVALS, or HGETALL with :marshal_keys
    def each_value(&block)
      values.each(&block)
    end

    # Return the size of the dict. Redis: HLEN
    def size
      redis.hlen(key)
    end
    alias_method :length, :size

    # Returns true if dict is empty
    def empty?
      size == 0
    end

    # Set keys in bulk, takes a hash of field/values {'field1' => 'val1'}. Redis: HMSET
    def bulk_set(*args)
      raise ArgumentError, "Argument to bulk_set must be hash of key/value pairs" unless args.last.is_a?(::Hash)
      allow_expiration do
        redis.hmset(key, *args.last.inject([]){ |arr,kv|
          arr + [kv[0], marshal(kv[1], options[:marshal_keys][kv[0]])]
        })
      end
    end
    alias_method :update, :bulk_set

    # Set keys in bulk if they do not exist. Takes a hash of field/values {'field1' => 'val1'}. Redis: HSETNX
    def fill(pairs={})
      raise ArgumentError, "Argument to fill must be a hash of key/value pairs" unless pairs.is_a?(::Hash)
      allow_expiration do
        pairs.each do |field, value|
          redis.hsetnx(key, field, marshal(value, options[:marshal_keys][field]))
        end
      end
    end

    # Get keys in bulk, takes an array of fields as arguments. Redis: HMGET
    def bulk_get(*fields)
      hsh = {}
      get_fields = *fields.flatten
      return hsh if get_fields.empty?
      res = redis.hmget(key, get_fields)
      get_fields.each do |k|
        hsh[k] = unmarshal(res.shift, options[:marshal_keys][k])
      end
      hsh
    end

    # Get values in bulk, takes an array of fields as arguments.
    # Values are returned in a collection in the same order than their keys in *keys Redis: HMGET
    def bulk_values(*fields)
      get_fields = *fields.flatten
      return [] if get_fields.empty?
      res = redis.hmget(key, get_fields)
      get_fields.collect{|k| unmarshal(res.shift, options[:marshal_keys][k])}
    end

    # Increment value by integer at field. Redis: HINCRBY
    def incrby(field, by=1)
      allow_expiration do
        redis.hincrby(key, field, by)
      end
    end
    alias_method :incr, :incrby

    # Decrement value by integer at field. Redis: HINCRBY
    def decrby(field, by=1)
      incrby(field, -by)
    end
    alias_method :decr, :decrby

    # Increment value by float at field. Redis: HINCRBYFLOAT
    def incrbyfloat(field, by=1.0)
      allow_expiration do
        redis.hincrbyfloat(key, field, by)
      end
    end

    # Decrement value by float at field. Redis: HINCRBYFLOAT
    def decrbyfloat(field, by=1.0)
      incrbyfloat(field, -by)
    end
  end
end
