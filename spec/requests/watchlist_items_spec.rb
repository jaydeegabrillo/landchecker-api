require "swagger_helper"

RSpec.describe "Watchlist", type: :request do
  let(:user) { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }
  let(:other) { User.create!(email: "other@example.com", name: "Other", password: "password123") }
  let(:property) { create_property(title: "Richmond house") }
  let(:Authorization) { bearer_for(user) }

  path "/watchlist_items" do
    get "List my watchlist" do
      tags "Watchlist"
      description "Your saved properties, most recently saved first, 20 per page."
      produces "application/json"
      security [ { bearerAuth: [] } ]
      parameter name: :page, in: :query, required: false, schema: { type: :integer, minimum: 1, default: 1 }
      parameter name: :per_page, in: :query, required: false,
                schema: { type: :integer, minimum: 1, maximum: 100, default: 20 }

      response "200", "my saved properties" do
        schema "$ref" => "#/components/schemas/watchlist_page"

        let!(:older) { user.watchlist_items.create!(property: property, created_at: 1.day.ago) }
        let!(:newer) { user.watchlist_items.create!(property: create_property(title: "Flat")) }
        let!(:not_mine) { other.watchlist_items.create!(property: property) }

        run_test! do
          expect(json_body["data"].map { |item| item["id"] }).to eq([ newer.id, older.id ])
          expect(json_body["data"].last["property"]["title"]).to eq("Richmond house")
          expect(json_body["data"].last["property"]["watchlist_item_id"]).to eq(older.id)
          expect(json_body["meta"]["total"]).to eq(2)
        end
      end

      response "401", "not logged in" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { nil }

        run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
      end
    end

    post "Save a property" do
      tags "Watchlist"
      description "Adds a property to your watchlist. Your open websockets get a `watchlist_item_added` message."
      consumes "application/json"
      produces "application/json"
      security [ { bearerAuth: [] } ]
      parameter name: :body, in: :body, required: true, schema: {
        type: :object, required: %w[ property_id ], properties: { property_id: { type: :integer } }
      }

      response "201", "saved" do
        schema "$ref" => "#/components/schemas/watchlist_item"

        let(:body) { { property_id: property.id } }

        run_test! do
          expect(json_body["property"]["id"]).to eq(property.id)
          expect(user.watchlist_items.pluck(:property_id)).to eq([ property.id ])
        end
      end

      response "422", "already saved" do
        schema "$ref" => "#/components/schemas/validation_error"

        before { user.watchlist_items.create!(property: property) }

        let(:body) { { property_id: property.id } }

        run_test! { expect(json_body["error"]["details"]["property_id"]).to include("is already in the watchlist") }
      end

      response "404", "no such property" do
        schema "$ref" => "#/components/schemas/error"

        let(:body) { { property_id: 999_999 } }

        run_test! { expect(json_body["error"]["code"]).to eq("not_found") }
      end

      response "400", "property_id is missing" do
        schema "$ref" => "#/components/schemas/error"

        let(:body) { {} }

        run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
      end

      response "401", "not logged in" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { nil }
        let(:body) { { property_id: property.id } }

        run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
      end
    end
  end

  path "/watchlist_items/{id}" do
    parameter name: :id, in: :path, type: :integer, required: true

    delete "Remove a saved property" do
      tags "Watchlist"
      description "Removes one of your watchlist items. Someone else's item is 404, as if it did not exist. " \
                  "Your open websockets get a `watchlist_item_removed` message."
      security [ { bearerAuth: [] } ]

      response "204", "removed" do
        let(:id) { user.watchlist_items.create!(property: property).id }

        run_test! { expect(user.watchlist_items.count).to eq(0) }
      end

      response "404", "not found or not yours" do
        schema "$ref" => "#/components/schemas/error"

        let(:item) { other.watchlist_items.create!(property: property) }
        let(:id) { item.id }

        run_test! do
          expect(json_body["error"]["code"]).to eq("not_found")
          expect(WatchlistItem.exists?(item.id)).to be(true)
        end
      end

      response "401", "not logged in" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { nil }
        let(:id) { 1 }

        run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
      end
    end
  end

  describe "websocket messages" do
    let(:headers) { auth_headers_for(user).merge("CONTENT_TYPE" => "application/json") }

    it "tells the person's other devices when a property is saved" do
      expect { post "/watchlist_items", params: { property_id: property.id }.to_json, headers: headers }
        .to have_broadcasted_to(user).from_channel(UserChannel)
        .with(a_hash_including("type" => "watchlist_item_added"))
    end

    it "tells them when it is removed" do
      item = user.watchlist_items.create!(property: property)

      expect { delete "/watchlist_items/#{item.id}", headers: headers }
        .to have_broadcasted_to(user).from_channel(UserChannel)
        .with("type" => "watchlist_item_removed", "id" => item.id, "property_id" => property.id)
    end
  end
end
