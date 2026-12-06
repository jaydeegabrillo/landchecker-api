require "swagger_helper"

RSpec.describe "Properties", type: :request do
  def ids = json_body["data"].map { |property| property["id"] }

  path "/properties" do
    get "Search listings" do
      tags "Properties"
      description "Public. Lists properties, newest first by default, 20 per page. All filters are optional " \
                  "and combine with AND. Prices use the discounted price when there is one. If you send a valid " \
                  "token, each property also carries `watchlist_item_id` (null when not saved); an invalid token is 401. " \
                  "Answers are cached (Redis) until any listing changes, and carry an ETag: send it back in " \
                  "If-None-Match to get 304 Not Modified when nothing changed."
      produces "application/json"
      security [ {}, { bearerAuth: [] } ]

      parameter name: :q, in: :query, required: false, schema: { type: :string, maxLength: 100 },
                description: "Words to find in the title, address or suburb (partial words work)"
      parameter name: :suburb, in: :query, required: false, schema: { type: :string, maxLength: 100 },
                description: "Suburb or city contains this text"
      parameter name: :listing_type, in: :query, required: false, schema: { type: :string },
                description: "sale or rent; several allowed, comma separated"
      parameter name: :property_type, in: :query, required: false, schema: { type: :string },
                description: "house, apartment, townhouse, unit, land; comma separated"
      parameter name: :status, in: :query, required: false, schema: { type: :string },
                description: "available, under_offer, sold, leased; comma separated"
      parameter name: :min_price, in: :query, required: false, schema: { type: :number }
      parameter name: :max_price, in: :query, required: false, schema: { type: :number }
      parameter name: :min_rooms, in: :query, required: false, schema: { type: :integer }
      parameter name: :rooms, in: :query, required: false, schema: { type: :integer },
                description: "Same as min_rooms (the name the web app uses in its URL)"
      parameter name: :max_rooms, in: :query, required: false, schema: { type: :integer }
      parameter name: :sort, in: :query, required: false,
                schema: { type: :string, enum: %w[ newest price_asc price_desc ], default: "newest" }
      parameter name: :page, in: :query, required: false, schema: { type: :integer, minimum: 1, default: 1 }
      parameter name: :per_page, in: :query, required: false,
                schema: { type: :integer, minimum: 1, maximum: 100, default: 20 }
      parameter name: "If-None-Match", in: :header, required: false, schema: { type: :string },
                description: "The ETag of an earlier answer to the same request"

      response "200", "a page of properties" do
        schema "$ref" => "#/components/schemas/property_page"

        let!(:richmond_house) do
          create_property(title: "Richmond house", suburb_or_city: "Richmond", price: 1_200_000,
                          discount_price: 1_100_000, rooms: 4, created_at: 3.days.ago)
        end
        let!(:southbank_flat) do
          create_property(title: "River flat", suburb_or_city: "Southbank", property_type: "apartment",
                          listing_type: "rent", price: 650, rooms: 2, created_at: 2.days.ago)
        end
        let!(:hawthorn_townhouse) do
          create_property(title: "Hawthorn townhouse", suburb_or_city: "Hawthorn", property_type: "townhouse",
                          price: 950_000, rooms: 3, status: "sold", created_at: 1.day.ago)
        end

        context "with no filters" do
          run_test! do
            expect(ids).to eq([ hawthorn_townhouse.id, southbank_flat.id, richmond_house.id ])
            expect(json_body["meta"]).to eq("page" => 1, "per_page" => 20, "total" => 3, "total_pages" => 1)

            first = json_body["data"].last
            expect(first["price"]).to eq(1_200_000.0)
            expect(first["discount_price"]).to eq(1_100_000.0)
            expect(first).not_to have_key("watchlist_item_id")
          end
        end

        context "searching part of a suburb, in any case" do
          let(:q) { "RICH" }

          run_test! { expect(ids).to eq([ richmond_house.id ]) }
        end

        context "filtering by suburb" do
          let(:suburb) { "south" }

          run_test! { expect(ids).to eq([ southbank_flat.id ]) }
        end

        context "filtering by listing type, property types and status" do
          let(:listing_type) { "sale" }
          let(:property_type) { "house,townhouse" }
          let(:status) { "available" }

          run_test! { expect(ids).to eq([ richmond_house.id ]) }
        end

        context "filtering by price, using the discounted price" do
          let(:min_price) { "1000000" }
          let(:max_price) { "1150000" }

          run_test! { expect(ids).to eq([ richmond_house.id ]) }
        end

        context "filtering by rooms" do
          let(:min_rooms) { 3 }
          let(:max_rooms) { 3 }

          run_test! { expect(ids).to eq([ hawthorn_townhouse.id ]) }
        end

        context "with rooms, the web app's name for min_rooms" do
          let(:rooms) { 4 }

          run_test! { expect(ids).to eq([ richmond_house.id ]) }
        end

        context "sorting by price, cheapest first" do
          let(:sort) { "price_asc" }

          run_test! { expect(ids).to eq([ southbank_flat.id, hawthorn_townhouse.id, richmond_house.id ]) }
        end

        context "paging" do
          let(:per_page) { 2 }
          let(:page) { 2 }

          run_test! do
            expect(ids).to eq([ richmond_house.id ])
            expect(json_body["meta"]).to eq("page" => 2, "per_page" => 2, "total" => 3, "total_pages" => 2)
          end
        end

        context "with a search that matches nothing" do
          let(:q) { "nowhere" }

          run_test! do
            expect(json_body["data"]).to eq([])
            expect(json_body["meta"]["total"]).to eq(0)
          end
        end

        context "with a search containing % or _, which are matched literally" do
          let(:q) { "%" }

          run_test! { expect(json_body["data"]).to eq([]) }
        end

        context "when logged in, each property says whether it is saved" do
          let(:user) { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }
          let!(:saved) { user.watchlist_items.create!(property: richmond_house) }
          let(:Authorization) { bearer_for(user) }

          run_test! do
            by_id = json_body["data"].index_by { |property| property["id"] }
            expect(by_id[richmond_house.id]["watchlist_item_id"]).to eq(saved.id)
            expect(by_id[southbank_flat.id]["watchlist_item_id"]).to be_nil
          end
        end
      end

      response "304", "not modified: nothing changed since the ETag was given" do
        # The parameter `status` needs a value here: after a request, RSpec's own
        # `status` method returns the HTTP status, which rswag would send.
        let(:status) { "available" }
        let(:url) { "/properties?status=available" }
        before { get url; @etag = response.headers["ETag"] }
        let(:"If-None-Match") { @etag }

        run_test! { expect(response.body).to be_empty }
      end

      response "400", "a filter value is not valid" do
        schema "$ref" => "#/components/schemas/error"

        {
          listing_type: "castle", property_type: "house,castle", status: "gone", sort: "random",
          min_price: "cheap", max_rooms: "lots", page: "0", per_page: "101", q: "x" * 101
        }.each do |param, value|
          context "with #{param}=#{value.to_s.truncate(12)}" do
            let(param) { value }

            run_test! do
              expect(json_body["error"]["code"]).to eq("bad_request")
              expect(json_body["error"]["message"]).to include(param.to_s)
            end
          end
        end
      end

      response "401", "a token was sent but it is invalid" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { "Bearer garbage" }

        run_test! { expect(json_body["error"]["code"]).to eq("invalid_token") }
      end
    end

    post "Create a listing" do
      tags "Properties"
      description "Creates a listing with you as its seller (`seller_id`). Only you can edit or delete it, and it " \
                  "shows in `GET /users/{your id}/properties`. Contact details: `contact_name` defaults to your " \
                  "name and `contact_email` to your email when you leave them out; send `contact_phone` too, or " \
                  "instead (null clears a field). A listing needs a contact name and an email or phone number."
      consumes "application/json"
      produces "application/json"
      security [ { bearerAuth: [] } ]
      parameter name: :body, in: :body, required: true, schema: {
        type: :object,
        required: %w[ property ],
        properties: {
          property: {
            "$ref" => "#/components/schemas/property_input",
            required: %w[ title price rooms property_type listing_type address suburb_or_city ]
          }
        }
      }

      let(:user) { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }
      let(:Authorization) { bearer_for(user) }
      let(:valid_attributes) do
        { title: "Sunny flat", price: 600, rooms: 2, property_type: "apartment", listing_type: "rent",
          address: "5 Lane St", suburb_or_city: "Carlton", latitude: -37.8, longitude: 144.96 }
      end

      response "201", "created" do
        schema "$ref" => "#/components/schemas/property"

        context "without contact details: your account's name and email are used" do
          let(:body) { { property: valid_attributes } }

          run_test! do
            expect(json_body["title"]).to eq("Sunny flat")
            expect(json_body["status"]).to eq("available")
            expect(json_body).to include("seller_id" => user.id, "contact_name" => "Jane",
                                         "contact_email" => "jane@example.com", "contact_phone" => nil)
            expect(Property.find(json_body["id"]).seller).to eq(user)
          end
        end

        context "with contact details of your own choosing" do
          let(:body) do
            { property: valid_attributes.merge(contact_name: "Jane's agent", contact_email: nil,
                                               contact_phone: "0412 345 678") }
          end

          run_test! do
            expect(json_body).to include("contact_name" => "Jane's agent", "contact_email" => nil,
                                         "contact_phone" => "0412 345 678")
          end
        end

        context "trying to set someone else as the seller" do
          let(:other) { User.create!(email: "other@example.com", name: "Other", password: "password123") }
          let(:body) { { property: valid_attributes.merge(seller_id: other.id) } }

          run_test! { expect(json_body["seller_id"]).to eq(user.id) }
        end
      end

      response "422", "validation failed" do
        schema "$ref" => "#/components/schemas/validation_error"

        context "with bad listing fields" do
          let(:body) { { property: valid_attributes.merge(price: -1, property_type: "castle", title: "") } }

          run_test! { expect(json_body["error"]["details"].keys).to include("price", "property_type", "title") }
        end

        context "with no way to contact the seller" do
          let(:body) { { property: valid_attributes.merge(contact_email: nil, contact_phone: nil) } }

          run_test! do
            expect(json_body["error"]["details"]).to eq("contact_email" => [ "or phone number is required" ])
          end
        end
      end

      response "400", "the body has no property object, or a field is a list or an object" do
        schema "$ref" => "#/components/schemas/error"

        context "with an empty body" do
          let(:body) { {} }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "with a list as the price next to valid fields" do
          let(:body) { { property: valid_attributes.merge(price: [ 1, 2 ]) } }

          run_test! do
            expect(json_body["error"]["message"]).to include("price")
            expect(Property.count).to eq(0)
          end
        end
      end

      response "401", "not logged in" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { nil }
        let(:body) { { property: valid_attributes } }

        run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
      end
    end
  end

  path "/properties/{id}" do
    parameter name: :id, in: :path, type: :integer, required: true

    get "Show a listing" do
      tags "Properties"
      description "Public. One property. With a valid token it also carries `watchlist_item_id`. " \
                  "Answers are cached (Redis) until any listing changes, and carry an ETag: send it back in " \
                  "If-None-Match to get 304 Not Modified when nothing changed."
      produces "application/json"
      security [ {}, { bearerAuth: [] } ]
      parameter name: "If-None-Match", in: :header, required: false, schema: { type: :string },
                description: "The ETag of an earlier answer to the same request"

      response "200", "the property" do
        schema "$ref" => "#/components/schemas/property"

        let(:property) { create_property(latitude: -37.8236, longitude: 144.998) }
        let(:id) { property.id }

        context "with images" do
          before do
            property.images.create!(url: "https://example.com/2.jpg", position: 1, alt_text: "Kitchen")
            property.images.create!(url: "https://example.com/1.jpg", position: 0, alt_text: "Front")
          end

          run_test! do
            expect(json_body["id"]).to eq(property.id)
            expect(json_body["latitude"]).to eq(-37.8236)
            expect(json_body.keys).to match_array(%w[
              id title description price discount_price rooms property_type listing_type status
              address suburb_or_city latitude longitude created_at updated_at images cover_image_url map_url
              seller_id contact_name contact_email contact_phone
            ])
            expect(json_body["map_url"]).to start_with("https://www.google.com/maps/search/?api=1&query=-37.8236%2C")
            expect(json_body["images"].map { |image| image["url"] }).to eq(%w[ https://example.com/1.jpg https://example.com/2.jpg ])
            expect(json_body["images"].first.keys).to match_array(%w[ id url alt_text position ])
            expect(json_body["cover_image_url"]).to eq("https://example.com/1.jpg")
          end
        end

        context "without images" do
          run_test! do
            expect(json_body["images"]).to eq([])
            expect(json_body["cover_image_url"]).to eq(PropertyImage::PLACEHOLDER_URL)
          end
        end
      end

      response "304", "not modified: nothing changed since the ETag was given" do
        let(:id) { create_property.id }
        let(:url) { "/properties/#{id}" }
        before { get url; @etag = response.headers["ETag"] }
        let(:"If-None-Match") { @etag }

        run_test! { expect(response.body).to be_empty }
      end

      response "404", "no such property" do
        schema "$ref" => "#/components/schemas/error"

        let(:id) { 999_999 }

        run_test! { expect(json_body["error"]["code"]).to eq("not_found") }
      end
    end

    patch "Update a listing" do
      tags "Properties"
      description "Updates your own listing; send only the fields to change. Changes to price, discount_price " \
                  "or status are pushed to every open websocket on `PropertyUpdatesChannel`."
      consumes "application/json"
      produces "application/json"
      security [ { bearerAuth: [] } ]
      parameter name: :body, in: :body, required: true, schema: {
        type: :object, required: %w[ property ],
        properties: { property: { "$ref" => "#/components/schemas/property_input" } }
      }

      let(:property) { create_property(price: 900_000) }
      let(:id) { property.id }
      let(:Authorization) { bearer_for(listing_owner) }

      response "200", "updated" do
        schema "$ref" => "#/components/schemas/property"

        context "changing the price and status" do
          let(:body) { { property: { discount_price: 850_000, status: "under_offer" } } }

          run_test! do
            expect(json_body["discount_price"]).to eq(850_000.0)
            expect(property.reload.status).to eq("under_offer")
          end
        end

        context "removing the discount with null" do
          before { property.update!(discount_price: 800_000) }

          let(:body) { { property: { discount_price: nil } } }

          run_test! { expect(property.reload.discount_price).to be_nil }
        end
      end

      response "422", "validation failed" do
        schema "$ref" => "#/components/schemas/validation_error"

        let(:body) { { property: { discount_price: 950_000 } } }

        run_test! { expect(json_body["error"]["details"].keys).to eq([ "discount_price" ]) }
      end

      response "403", "the listing is not yours" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { bearer_for(User.create!(email: "other@example.com", name: "Other", password: "password123")) }
        let(:body) { { property: { price: 1 } } }

        context "it belongs to someone else" do
          run_test! do
            expect(json_body["error"]["code"]).to eq("forbidden")
            expect(property.reload.price).to eq(900_000)
          end
        end

        context "it has no seller account (e.g. an agency listing)" do
          let(:Authorization) { bearer_for(listing_owner) }

          before { property.update!(seller: nil) }

          run_test! { expect(property.reload.price).to eq(900_000) }
        end
      end

      response "404", "no such property" do
        schema "$ref" => "#/components/schemas/error"

        let(:id) { 999_999 }
        let(:body) { { property: { price: 1 } } }

        run_test! { expect(json_body["error"]["code"]).to eq("not_found") }
      end

      response "401", "not logged in" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { nil }
        let(:body) { { property: { price: 1 } } }

        run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
      end
    end

    delete "Delete a listing" do
      tags "Properties"
      description "Deletes your own listing. It also disappears from everyone's watchlist."
      security [ { bearerAuth: [] } ]

      let(:property) { create_property }
      let(:id) { property.id }
      let(:Authorization) { bearer_for(listing_owner) }

      response "204", "deleted" do
        before do
          User.create!(email: "fan@example.com", name: "Fan", password: "password123").watchlist_items.create!(property: property)
        end

        run_test! do
          expect(Property.exists?(property.id)).to be(false)
          expect(WatchlistItem.count).to eq(0)
        end
      end

      response "403", "the listing is not yours" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { bearer_for(User.create!(email: "other@example.com", name: "Other", password: "password123")) }

        run_test! { expect(Property.exists?(property.id)).to be(true) }
      end

      response "404", "no such property" do
        schema "$ref" => "#/components/schemas/error"

        let(:id) { 999_999 }

        run_test! { expect(json_body["error"]["code"]).to eq("not_found") }
      end

      response "401", "not logged in" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { nil }

        run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
      end
    end
  end

  describe "live updates" do
    let(:property) { create_property(price: 900_000, status: "available") }
    let(:headers) { auth_headers_for(listing_owner).merge("CONTENT_TYPE" => "application/json") }

    def update(attributes)
      patch "/properties/#{property.id}", params: { property: attributes }.to_json, headers: headers
    end

    it "broadcasts only the changed price, discount or status, in the web app's PropertyUpdate shape" do
      expect { update(discount_price: 850_000, status: "under_offer", title: "New title") }
        .to have_broadcasted_to("property_updates").with { |message|
          expect(message.keys).to match_array(%w[ id discount_price status changed_at ])
          expect(message).to include("id" => property.id, "discount_price" => 850_000.0, "status" => "under_offer")
          expect(Time.iso8601(message["changed_at"])).to be_within(1.minute).of(Time.current)
        }
    end

    it "broadcasts nothing when only other fields change" do
      expect { update(title: "New title") }.not_to have_broadcasted_to("property_updates")
    end
  end
end
