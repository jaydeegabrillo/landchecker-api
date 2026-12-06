# "My listings": GET /users/:user_id/properties lists the properties a person
# is the seller of, in every status, newest first. Only your own: any other id
# is 403 (whether or not it exists), like the account endpoints. Never cached,
# because it is private to one person.
class UserListingsController < ApplicationController
  include Pagination

  def index
    unless params[:user_id].to_s == current_user.id.to_s
      raise ErrorRendering::Forbidden, "You can only see your own listings"
    end

    relation = current_user.listings.includes(:images).order(created_at: :desc, id: :desc)
    listings, meta = paginate(relation)
    saved = current_user.watchlist_items.where(property_id: listings.map(&:id)).pluck(:property_id, :id).to_h

    render json: { data: listings.map { |p| p.api_json(watchlist_item_id: saved[p.id]) }, meta: meta }
  end
end
