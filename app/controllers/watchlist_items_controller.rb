# The logged-in person's saved properties. Changes are pushed to their open
# websockets (UserChannel) so their other tabs and devices stay in sync.
class WatchlistItemsController < ApplicationController
  include Pagination

  # Two saves racing past the uniqueness validation are stopped by the unique index.
  rescue_from ActiveRecord::RecordNotUnique do
    render_error status: :unprocessable_entity, code: "validation_failed",
                 message: "Validation failed", details: { property_id: [ "is already in the watchlist" ] }
  end

  def index
    items, meta = paginate(current_user.watchlist_items.includes(property: :images).order(created_at: :desc, id: :desc))

    render json: { data: items.map { |item| item_json(item) }, meta: meta }
  end

  def create
    property = Property.find_by(id: params.expect(:property_id).to_s) or raise ActiveRecord::RecordNotFound
    item = current_user.watchlist_items.create!(property: property)

    UserChannel.broadcast_to(current_user, { type: "watchlist_item_added", watchlist_item: item_json(item) })
    render json: item_json(item), status: :created
  end

  def destroy
    item = current_user.watchlist_items.find(params[:id]) # someone else's item is simply not found
    item.destroy!

    UserChannel.broadcast_to(current_user, { type: "watchlist_item_removed", id: item.id, property_id: item.property_id })
    head :no_content
  end

  private
    def item_json(item)
      { id: item.id, created_at: item.created_at, property: item.property.api_json(watchlist_item_id: item.id) }
    end
end
