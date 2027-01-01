require File.dirname(__FILE__) + '/base_object'

class Redis
  #
  # Class representing a Redis enumerable type (list, set, sorted set, or hash).
  #
  class EnumerableObject < BaseObject
    include Enumerable

    # Iterate through each member. Redis::Objects mixes in Enumerable,
    # so you can also use familiar methods like +collect+, +detect+, and so forth.
    def each(&block)
      value.each(&block)
    end

    # Only unfiltered counts can use Redis's constant-time length commands.
    def count(*args)
      return size if args.empty? && !block_given?
      super
    end

    def sort(options={})
      return super() if block_given?
      options[:order] = "asc alpha" if options.keys.count == 0  # compat with Ruby
      val = redis.sort(key, **options)
      val.is_a?(Array) ? val.map{|v| unmarshal(v)} : val
    end

    # ActiveSupport's core extension `Enumerable#as_json` implementation is incompatible with ours.
    def as_json(*)
      to_hash
    end

    private

    # Slice by a Ruby Range. Redis includes both ends and counts from the end if
    # an index is negative, so 0..-1 and 1.. can be passed on as well.
    def slice_range(indexes)
      first = indexes.begin || 0
      last  = indexes.end   || -1
      if indexes.exclude_end? && indexes.end
        return [] if last == 0  # nothing comes before the first element
        last -= 1
      end
      range(first, last)
    end
  end
end
