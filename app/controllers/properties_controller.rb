# Public listing search. A logged-in person (valid Bearer token) also sees which
# properties they saved; a token that is sent but invalid is still a 401.
class PropertiesController < ApplicationController
  include Pagination

  skip_before_action :authenticate!
  before_action :authenticate!, if: -> { request.authorization.present? }

  def index
    properties, meta = paginate(PropertySearch.new(params).relation)
    saved = saved_item_ids(properties)

    render json: { data: properties.map { |property| property_json(property, saved) }, meta: meta }
  end

  def show
    property = Property.find(params[:id])

    render json: property_json(property, saved_item_ids([ property ]))
  end

  private
    def logged_in? = current_claims.present?

    # property_id => watchlist item id, in one query for the whole page.
    def saved_item_ids(properties)
      return {} unless logged_in?

      current_user.watchlist_items.where(property_id: properties.map(&:id)).pluck(:property_id, :id).to_h
    end

    def property_json(property, saved)
      return property.api_json unless logged_in?

      property.api_json(watchlist_item_id: saved[property.id])
    end
end
