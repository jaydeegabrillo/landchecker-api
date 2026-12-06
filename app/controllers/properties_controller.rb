# Listings. Reading is public: a logged-in person (valid Bearer token) also sees
# which properties they saved, and a token that is sent but invalid is a 401.
# Creating needs a login; editing and deleting are for the listing's owner only.
class PropertiesController < ApplicationController
  include Pagination

  PERMITTED = %i[
    title description price discount_price rooms property_type listing_type status
    address suburb_or_city latitude longitude
  ].freeze

  # Reading is public. Declaring `before_action :authenticate!` again here would
  # replace the app-wide callback and leave create/update/destroy unprotected,
  # so the optional check has its own name.
  skip_before_action :authenticate!, only: %i[ index show ]
  before_action :authenticate_if_token_sent, only: %i[ index show ]
  before_action :reject_lists_and_objects, only: %i[ create update ]
  before_action :set_owned_property, only: %i[ update destroy ]

  def index
    properties, meta = paginate(PropertySearch.new(params).relation.includes(:images))
    saved = saved_item_ids(properties)

    render json: { data: properties.map { |property| property_json(property, saved) }, meta: meta }
  end

  def show
    property = Property.find(params[:id])

    render json: property_json(property, saved_item_ids([ property ]))
  end

  def create
    property = current_user.properties.create!(property_params)

    render json: property_json(property, {}), status: :created
  end

  def update
    @property.update!(property_params)
    PropertyUpdatesChannel.broadcast_change(@property)

    render json: property_json(@property, saved_item_ids([ @property ]))
  end

  def destroy
    @property.destroy!

    head :no_content
  end

  private
    def authenticate_if_token_sent
      authenticate! if request.authorization.present?
    end

    def logged_in? = current_claims.present?

    def property_params
      params.expect(property: PERMITTED)
    end

    # 404 when it does not exist, 403 when it is someone else's.
    def set_owned_property
      @property = Property.find(params[:id])
      raise ErrorRendering::Forbidden, "You can only change your own listings" unless @property.user_id == current_user.id
    end

    # params.expect silently drops a list or object next to valid fields, which
    # would make part of the request vanish without an error. Refuse it instead.
    def reject_lists_and_objects
      fields = params[:property]
      return unless fields.respond_to?(:key?) # a missing property object is params.expect's 400

      wrong = PERMITTED.select { |name| fields[name].is_a?(Array) || fields[name].respond_to?(:key?) }
      return if wrong.empty?

      render_error status: :bad_request, code: "bad_request", message: "Fields must be single values: #{wrong.join(', ')}"
    end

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
