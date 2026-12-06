# Keeps listing answers (search result pages and single listings) in Rails.cache,
# which is Redis when REDIS_URL is set. Every key carries a "version"; any change
# to a listing or its photos picks a new version (see Property and PropertyImage),
# so all older answers stop being used at once and simply expire. Answers are the
# same for everyone: each person's saved hearts are added after the read.
module PropertyCache
  TTL = 10.minutes
  VERSION_KEY = "properties/version".freeze

  module_function

  # The cached value for these key parts, or the block's value (then stored).
  def fetch(*parts, &block)
    Rails.cache.fetch([ "properties", version, *parts ], expires_in: TTL, &block)
  end

  # Called after any listing or photo change is saved.
  def expire!
    Rails.cache.write(VERSION_KEY, SecureRandom.hex(8))
  end

  def version
    Rails.cache.fetch(VERSION_KEY) { SecureRandom.hex(8) }
  end
end
