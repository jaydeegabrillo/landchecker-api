require "rails_helper"

# GET /properties and GET /properties/:id are served from Rails.cache (Redis in
# development and production). Any change to a listing or its photos clears
# every cached answer, and each person's saved hearts are added after the read.
RSpec.describe "Property caching", type: :request do
  # The SQL statements that read properties while the block runs.
  def property_queries
    queries = []
    callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?('FROM "properties"') }
    ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { yield }
    queries
  end

  def ids = json_body["data"].map { |property| property["id"] }

  let!(:house) { create_property(title: "House", price: 900_000, created_at: 2.days.ago) }
  let!(:flat) { create_property(title: "Flat", listing_type: "rent", price: 600, created_at: 1.day.ago) }

  describe "GET /properties" do
    it "answers a repeated search without reading properties again" do
      get "/properties", params: { listing_type: "sale" }
      expect(ids).to eq([ house.id ])

      queries = property_queries { get "/properties", params: { listing_type: "sale" } }
      expect(queries).to be_empty
      expect(ids).to eq([ house.id ])
    end

    it "keeps different searches and pages apart" do
      get "/properties", params: { listing_type: "sale" }
      get "/properties", params: { listing_type: "rent" }
      expect(ids).to eq([ flat.id ])

      get "/properties", params: { per_page: 1, page: 2 }
      expect(ids).to eq([ house.id ])
      get "/properties", params: { per_page: 1, page: 1 }
      expect(ids).to eq([ flat.id ])
    end

    it "shows a changed price straight away" do
      get "/properties"
      house.update!(price: 850_000)

      get "/properties"
      expect(json_body["data"].find { |p| p["id"] == house.id }["price"]).to eq(850_000.0)
    end

    it "shows new listings and drops deleted ones straight away" do
      get "/properties"
      added = create_property(title: "New")
      flat.destroy!

      get "/properties"
      expect(ids).to eq([ added.id, house.id ])
    end

    it "shows a new photo straight away" do
      get "/properties"
      house.images.create!(url: "https://example.com/new.jpg", position: 0)

      get "/properties"
      expect(json_body["data"].find { |p| p["id"] == house.id }["cover_image_url"]).to eq("https://example.com/new.jpg")
    end

    it "gives each person their own saved hearts from the shared cache" do
      jane = User.create!(email: "jane@example.com", name: "Jane", password: "password123")
      john = User.create!(email: "john@example.com", name: "John", password: "password123")
      item = jane.watchlist_items.create!(property: house)

      get "/properties", headers: auth_headers_for(jane)
      expect(json_body["data"].to_h { |p| [ p["id"], p["watchlist_item_id"] ] }).to eq(house.id => item.id, flat.id => nil)

      get "/properties", headers: auth_headers_for(john)
      expect(json_body["data"].map { |p| p["watchlist_item_id"] }).to eq([ nil, nil ])

      get "/properties"
      expect(json_body["data"].first).not_to have_key("watchlist_item_id")
    end

    it "still refuses a bad filter" do
      get "/properties", params: { sort: "cheapest" }
      expect(response).to have_http_status(:bad_request)
    end

    it "answers 304 Not Modified when the results have not changed" do
      get "/properties"
      etag = response.headers["ETag"]
      expect(etag).to be_present

      get "/properties", headers: { "If-None-Match" => etag }
      expect(response).to have_http_status(:not_modified)

      house.update!(price: 850_000)
      get "/properties", headers: { "If-None-Match" => etag }
      expect(response).to have_http_status(:ok)
    end
  end

  describe "GET /properties/:id" do
    it "answers again without reading the property" do
      get "/properties/#{house.id}"
      queries = property_queries { get "/properties/#{house.id}" }

      expect(queries).to be_empty
      expect(json_body["title"]).to eq("House")
    end

    it "shows a change straight away" do
      get "/properties/#{house.id}"
      house.update!(status: "sold")

      get "/properties/#{house.id}"
      expect(json_body["status"]).to eq("sold")
    end

    it "is still a 404 for a missing listing" do
      get "/properties/999999"
      expect(response).to have_http_status(:not_found)
    end
  end
end
