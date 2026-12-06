require "swagger_helper"

RSpec.describe "My listings", type: :request do
  let(:jane) { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }
  let(:john) { User.create!(email: "john@example.com", name: "John", password: "password123") }

  def listing(seller, title, **attributes)
    Property.create!({
      seller: seller, title: title, price: 500_000, rooms: 2, property_type: "unit", listing_type: "sale",
      address: "1 Test St", suburb_or_city: "Carlton", contact_name: "Someone", contact_email: "someone@example.com"
    }.merge(attributes))
  end

  path "/users/{user_id}/properties" do
    parameter name: :user_id, in: :path, type: :integer, required: true,
              description: "Your own user id (from POST /login)"

    get "My listings" do
      tags "Properties"
      description "The listings you are the seller of, in every status (available, under offer, sold, leased), " \
                  "newest first, 20 per page. Each carries `watchlist_item_id` like the search does. You can only " \
                  "list your own: any other id is 403. Not cached."
      produces "application/json"
      security [ { bearerAuth: [] } ]
      parameter name: :page, in: :query, required: false, schema: { type: :integer, minimum: 1, default: 1 }
      parameter name: :per_page, in: :query, required: false,
                schema: { type: :integer, minimum: 1, maximum: 100, default: 20 }

      let(:user_id) { jane.id }
      let(:Authorization) { bearer_for(jane) }

      response "200", "your listings" do
        schema "$ref" => "#/components/schemas/property_page"

        context "with listings of your own and other people's" do
          let!(:older) { listing(jane, "Older flat", created_at: 2.days.ago) }
          let!(:sold) { listing(jane, "Sold house", status: "sold", created_at: 1.day.ago) }
          let!(:newest) { listing(jane, "Newest unit") }

          before do
            listing(john, "John's place")
            listing(nil, "Agency listing")
            jane.watchlist_items.create!(property: older)
          end

          run_test! do
            expect(json_body["data"].map { |p| p["title"] }).to eq([ "Newest unit", "Sold house", "Older flat" ])
            expect(json_body["data"].map { |p| p["seller_id"] }.uniq).to eq([ jane.id ])
            expect(json_body["data"].last["watchlist_item_id"]).to eq(jane.watchlist_items.first.id)
            expect(json_body["data"].first["watchlist_item_id"]).to be_nil
            expect(json_body["meta"]).to eq("page" => 1, "per_page" => 20, "total" => 3, "total_pages" => 1)
          end
        end

        context "page by page" do
          let(:per_page) { 2 }
          let(:page) { 2 }

          before { 3.times { |i| listing(jane, "Listing #{i}", created_at: i.days.ago) } }

          run_test! do
            expect(json_body["data"].map { |p| p["title"] }).to eq([ "Listing 2" ])
            expect(json_body["meta"]).to include("page" => 2, "total" => 3, "total_pages" => 2)
          end
        end

        context "when you have not listed anything" do
          before { listing(john, "John's place") }

          run_test! do
            expect(json_body["data"]).to eq([])
            expect(json_body["meta"]["total"]).to eq(0)
          end
        end
      end

      response "403", "that is someone else's id" do
        schema "$ref" => "#/components/schemas/error"

        let(:user_id) { john.id }

        before { listing(john, "John's place") }

        run_test! { expect(json_body["error"]["code"]).to eq("forbidden") }
      end

      response "400", "a bad page number" do
        schema "$ref" => "#/components/schemas/error"

        let(:page) { 0 }

        run_test! { expect(json_body["error"]["message"]).to eq("Invalid parameter: page") }
      end

      response "401", "not logged in" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { nil }

        run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
      end
    end
  end
end
