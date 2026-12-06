# Turns the query string of GET /properties into a database query.
# Every filter is optional and they combine with AND. A value we cannot use
# raises ErrorRendering::BadRequest naming the parameter (shown to the client as 400).
class PropertySearch
  # The price people actually pay: the discounted one when there is one. Indexed.
  EFFECTIVE_PRICE = "COALESCE(properties.discount_price, properties.price)".freeze
  SORTS = {
    "newest" => "properties.created_at DESC, properties.id DESC",
    "price_asc" => "#{EFFECTIVE_PRICE} ASC, properties.id ASC",
    "price_desc" => "#{EFFECTIVE_PRICE} DESC, properties.id DESC"
  }.freeze
  MAX_TEXT_LENGTH = 100
  # Every query parameter that changes the results (paging aside).
  FILTERS = %i[ q suburb listing_type property_type status min_price max_price min_rooms rooms max_rooms sort ].freeze

  def initialize(params)
    @params = params
  end

  def relation
    scope = Property.all
    scope = text_filter(scope)
    scope = scope.where(listing_type: list(:listing_type, Property.listing_types.keys)) if present?(:listing_type)
    scope = scope.where(property_type: list(:property_type, Property.property_types.keys)) if present?(:property_type)
    scope = scope.where(status: list(:status, Property.statuses.keys)) if present?(:status)
    scope = scope.where("#{EFFECTIVE_PRICE} >= ?", number(:min_price)) if present?(:min_price)
    scope = scope.where("#{EFFECTIVE_PRICE} <= ?", number(:max_price)) if present?(:max_price)
    scope = scope.where(rooms: whole_number(:min_rooms)..) if present?(:min_rooms)
    scope = scope.where(rooms: whole_number(:rooms)..) if present?(:rooms) # the web app's name for min_rooms
    scope = scope.where(rooms: ..whole_number(:max_rooms)) if present?(:max_rooms)
    scope.order(Arel.sql(sort_order))
  end

  # The filters as sent, in a fixed order, for naming a cached answer:
  # the same search always gives the same key. Call relation first, which
  # checks every value.
  def cache_key
    FILTERS.filter_map { |name| "#{name}=#{params[name].to_s.strip}" if present?(name) }.join("&")
  end

  private
    attr_reader :params

    def present?(name) = params[name].present?

    def text_filter(scope)
      if present?(:q)
        pattern = like_pattern(:q)
        scope = scope.where("properties.title ILIKE :p OR properties.address ILIKE :p OR properties.suburb_or_city ILIKE :p", p: pattern)
      end
      scope = scope.where("properties.suburb_or_city ILIKE ?", like_pattern(:suburb)) if present?(:suburb)
      scope
    end

    # "contains" pattern; % and _ typed by the person are matched literally.
    def like_pattern(name)
      value = text(name)
      "%#{ActiveRecord::Base.sanitize_sql_like(value)}%"
    end

    def text(name)
      value = params[name]
      invalid!(name) unless value.is_a?(String) && value.length <= MAX_TEXT_LENGTH
      value.strip
    end

    # "house,townhouse" -> ["house", "townhouse"]; every entry must be allowed.
    def list(name, allowed)
      values = text(name).split(",").map(&:strip).reject(&:empty?)
      invalid!(name) if values.empty? || (values - allowed).any?
      values
    end

    def number(name)
      BigDecimal(text(name))
    rescue ArgumentError
      invalid!(name)
    end

    def whole_number(name)
      Integer(text(name), 10, exception: false) || invalid!(name)
    end

    def sort_order
      return SORTS["newest"] unless present?(:sort)

      SORTS.fetch(text(:sort)) { invalid!(:sort) }
    end

    def invalid!(name)
      raise ErrorRendering::BadRequest, "Invalid parameter: #{name}"
    end
end
