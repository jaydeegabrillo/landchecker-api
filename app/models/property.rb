class Property < ApplicationRecord
  # Stored as plain strings; the database only accepts these values too.
  enum :property_type, %w[ house apartment townhouse unit land ].index_by(&:itself), validate: true
  enum :listing_type, %w[ sale rent ].index_by(&:itself), validate: true
  enum :status, %w[ available under_offer sold leased ].index_by(&:itself), validate: true

  # The person who listed it: only they can edit or delete it. Optional, because
  # a listing can come from somewhere else (an agency, an import); every listing
  # still has contact details, which are what buyers use to get in touch.
  belongs_to :seller, class_name: "User", optional: true, inverse_of: :listings
  has_many :watchlist_items, dependent: :delete_all
  has_many :images, -> { order(:position, :id) }, class_name: "PropertyImage", dependent: :delete_all, inverse_of: :property

  # Digits, spaces, + ( ) - and dots, with at least 6 digits: "+61 412 345 678", "(03) 9000 1234".
  PHONE_FORMAT = /\A(?=(?:\D*\d){6})[\d\s+().-]+\z/

  normalizes :contact_name, :contact_phone, with: ->(value) { value.strip.presence }
  normalizes :contact_email, with: ->(value) { value.strip.downcase.presence }

  validates :title, :address, :suburb_or_city, presence: true
  validates :contact_name, presence: true, length: { maximum: 100 }
  validates :contact_email, length: { maximum: 255 }, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_nil: true
  validates :contact_phone, length: { maximum: 30 }, format: { with: PHONE_FORMAT }, allow_nil: true
  validate :contact_email_or_phone
  validates :price, presence: true, numericality: { greater_than_or_equal_to: 0 }
  validates :discount_price, numericality: { greater_than_or_equal_to: 0 }, allow_nil: true
  validates :rooms, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  validates :latitude, numericality: { in: -90..90 }, allow_nil: true
  validates :longitude, numericality: { in: -180..180 }, allow_nil: true
  validate :discount_below_price
  validate :status_matches_listing_type

  # Cached search results and listings must never show an old version.
  after_commit { PropertyCache.expire! }

  API_ATTRIBUTES = %w[
    id title description rooms property_type listing_type status address suburb_or_city
    seller_id contact_name contact_email contact_phone created_at updated_at
  ].freeze
  NUMBER_ATTRIBUTES = %w[ price discount_price latitude longitude ].freeze

  # The JSON clients get. Money and coordinates are numbers, not strings.
  # Pass watchlist_item_id: (an id or nil) for a logged-in person; leave it out otherwise.
  # The first image, or a placeholder when there are none.
  def cover_image_url
    images.first&.url || PropertyImage::PLACEHOLDER_URL
  end

  MAP_SEARCH_URL = "https://www.google.com/maps/search/".freeze

  # A Google Maps link that opens the listing (the app on phones, the website
  # elsewhere): the exact spot when both coordinates are known, otherwise a
  # search for the street address.
  def map_url
    query = latitude && longitude ? "#{latitude.to_f},#{longitude.to_f}" : "#{address}, #{suburb_or_city}"
    "#{MAP_SEARCH_URL}?#{URI.encode_www_form(api: 1, query: query)}"
  end

  def api_json(watchlist_item_id: :omit)
    json = slice(API_ATTRIBUTES)
    NUMBER_ATTRIBUTES.each { |name| json[name] = self[name]&.to_f }
    json["images"] = images.map(&:api_json)
    json["cover_image_url"] = cover_image_url
    json["map_url"] = map_url
    json["watchlist_item_id"] = watchlist_item_id unless watchlist_item_id == :omit
    json
  end

  private
    def contact_email_or_phone
      errors.add(:contact_email, "or phone number is required") if contact_email.nil? && contact_phone.nil?
    end

    def discount_below_price
      return if discount_price.nil? || price.nil?

      errors.add(:discount_price, "must be less than the price") if discount_price >= price
    end

    # A sale can end as sold, a rental as leased, not the other way round.
    def status_matches_listing_type
      errors.add(:status, "can only be sold for a sale") if sold? && !sale?
      errors.add(:status, "can only be leased for a rental") if leased? && !rent?
    end
end
