require "swagger_helper"

RSpec.describe "Properties", type: :request do
  def ids = json_body["data"].map { |property| property["id"] }

  path "/properties" do
    get "Search listings" do
      tags "Properties"
      description "Public. Lists properties, newest first by default, 20 per page. All filters are optional " \
                  "and combine with AND. Prices use the discounted price when there is one. If you send a valid " \
                  "token, each property also carries `watchlist_item_id` (null when not saved); an invalid token is 401."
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
      parameter name: :max_rooms, in: :query, required: false, schema: { type: :integer }
      parameter name: :sort, in: :query, required: false,
                schema: { type: :string, enum: %w[ newest price_asc price_desc ], default: "newest" }
      parameter name: :page, in: :query, required: false, schema: { type: :integer, minimum: 1, default: 1 }
      parameter name: :per_page, in: :query, required: false,
                schema: { type: :integer, minimum: 1, maximum: 100, default: 20 }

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
  end

  path "/properties/{id}" do
    parameter name: :id, in: :path, type: :integer, required: true

    get "Show a listing" do
      tags "Properties"
      description "Public. One property. With a valid token it also carries `watchlist_item_id`."
      produces "application/json"
      security [ {}, { bearerAuth: [] } ]

      response "200", "the property" do
        schema "$ref" => "#/components/schemas/property"

        let(:property) { create_property(latitude: -37.8236, longitude: 144.998) }
        let(:id) { property.id }

        run_test! do
          expect(json_body["id"]).to eq(property.id)
          expect(json_body["latitude"]).to eq(-37.8236)
          expect(json_body.keys).to match_array(%w[
            id title description price discount_price rooms property_type listing_type status
            address suburb_or_city latitude longitude created_at updated_at
          ])
        end
      end

      response "404", "no such property" do
        schema "$ref" => "#/components/schemas/error"

        let(:id) { 999_999 }

        run_test! { expect(json_body["error"]["code"]).to eq("not_found") }
      end
    end
  end
end
