# Listings. Reading is public: a logged-in person (valid Bearer token) also sees
# which properties they saved, and a token that is sent but invalid is a 401.
# Creating needs a login; editing and deleting are for the listing's seller only.
class PropertiesController < ApplicationController
  include Pagination

  # seller_id is never accepted: the seller is whoever creates the listing.
  PERMITTED = %i[
    title description price discount_price rooms property_type listing_type status
    address suburb_or_city latitude longitude contact_name contact_email contact_phone
  ].freeze

  # Reading is public. Declaring `before_action :authenticate!` again here would
  # replace the app-wide callback and leave create/update/destroy unprotected,
  # so the optional check has its own name.
  skip_before_action :authenticate!, only: %i[ index show ]
  before_action :authenticate_if_token_sent, only: %i[ index show ]
  before_action :reject_lists_and_objects, only: %i[ create update ]
  before_action :set_owned_property, only: %i[ update destroy ]

  # Answers come from PropertyCache when this search and page were asked for
  # since the last listing change. Rails adds an ETag, so a client that sends
  # it back (If-None-Match) gets 304 Not Modified when nothing changed.
  def index
    search = PropertySearch.new(params)
    relation = search.relation # checks the filters: a bad one is a 400, never cached
    page, per_page = page_params

    page_json = PropertyCache.fetch("search", search.cache_key, page, per_page) do
      properties, meta = paginate(relation.includes(:images))
      { "data" => properties.map(&:api_json), "meta" => meta }
    end

    render json: page_json.merge("data" => with_saved(page_json["data"]))
  end

  def show
    id = params[:id].to_i
    json = PropertyCache.fetch("listing", id) { Property.includes(:images).find(id).api_json }

    render json: with_saved([ json ]).first
  end

  # Contact details the seller leaves out come from their account; a field sent
  # as null stays empty (e.g. phone only, no email).
  def create
    defaults = { "contact_name" => current_user.name, "contact_email" => current_user.email }
    property = current_user.listings.create!(property_params.to_h.reverse_merge(defaults))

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

    # 404 when it does not exist, 403 when it is someone else's or has no seller.
    def set_owned_property
      @property = Property.find(params[:id])
      raise ErrorRendering::Forbidden, "You can only change your own listings" unless @property.seller_id == current_user.id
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

    # Cached listing JSON plus this person's saved hearts (one query), or as is
    # for someone not logged in.
    def with_saved(listings)
      return listings unless logged_in?

      saved = current_user.watchlist_items.where(property_id: listings.map { |l| l["id"] }).pluck(:property_id, :id).to_h
      listings.map { |listing| listing.merge("watchlist_item_id" => saved[listing["id"]]) }
    end

    def property_json(property, saved)
      return property.api_json unless logged_in?

      property.api_json(watchlist_item_id: saved[property.id])
    end
end
