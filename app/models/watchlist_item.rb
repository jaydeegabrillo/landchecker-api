class WatchlistItem < ApplicationRecord
  belongs_to :user
  belongs_to :property

  validates :property_id, uniqueness: { scope: :user_id, message: "is already in the watchlist" }
end
