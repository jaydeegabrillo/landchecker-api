# A photo of a property, stored as a URL. `position` sets the display order;
# the lowest one is the cover image.
class PropertyImage < ApplicationRecord
  # Shown when a property has no images, so the frontend always has a picture.
  PLACEHOLDER_URL = "https://placehold.co/800x600/png?text=No+photo".freeze

  belongs_to :property

  validates :url, presence: true, length: { maximum: 2000 },
                  format: { with: %r{\Ahttps?://\S+\z}, message: "must be an http or https address", allow_blank: true }
  validates :alt_text, length: { maximum: 255 }
  validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  after_commit { PropertyCache.expire! } # the photos are part of the cached listing

  def api_json
    slice("id", "url", "alt_text", "position")
  end
end
