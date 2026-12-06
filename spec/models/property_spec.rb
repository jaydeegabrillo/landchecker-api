require "rails_helper"

RSpec.describe Property, type: :model do
  let(:owner) { User.create!(email: "owner@example.com", name: "Owner", password: "password123") }

  def build_property(**attributes)
    Property.new({
      user: owner,
      title: "Renovated family home",
      description: "Three bedrooms close to schools.",
      price: 850_000,
      rooms: 3,
      property_type: "house",
      listing_type: "sale",
      address: "12 Example St",
      suburb_or_city: "Richmond"
    }.merge(attributes))
  end

  it "is valid with the required fields and defaults to available" do
    property = build_property

    expect(property).to be_valid
    expect(property.status).to eq("available")
  end

  it "is deleted along with its owner's account" do
    build_property.save!

    expect { owner.destroy! }.to change(Property, :count).by(-1)
  end

  %i[ user title price rooms property_type listing_type address suburb_or_city ].each do |field|
    it "requires #{field}" do
      property = build_property(field => nil)

      expect(property).not_to be_valid
      expect(property.errors[field]).to be_present
    end
  end

  it "rejects a negative price or room count" do
    expect(build_property(price: -1)).not_to be_valid
    expect(build_property(rooms: -1)).not_to be_valid
  end

  it "allows no discount, and rejects a discount that is not below the price" do
    expect(build_property(discount_price: nil)).to be_valid
    expect(build_property(discount_price: 800_000)).to be_valid
    expect(build_property(discount_price: 850_000)).not_to be_valid
    expect(build_property(discount_price: -5)).not_to be_valid
  end

  it "rejects unknown property types, listing types and statuses with a validation error" do
    %i[ property_type listing_type status ].each do |field|
      property = build_property(field => "castle")

      expect(property).not_to be_valid
      expect(property.errors[field]).to be_present
    end
  end

  it "only allows sold for a sale and leased for a rental" do
    expect(build_property(listing_type: "sale", status: "sold")).to be_valid
    expect(build_property(listing_type: "rent", status: "leased")).to be_valid
    expect(build_property(listing_type: "rent", status: "sold")).not_to be_valid
    expect(build_property(listing_type: "sale", status: "leased")).not_to be_valid
  end

  it "accepts optional coordinates within range only" do
    expect(build_property(latitude: -37.8183, longitude: 144.9671)).to be_valid
    expect(build_property(latitude: 91, longitude: 0)).not_to be_valid
    expect(build_property(latitude: 0, longitude: 181)).not_to be_valid
  end

  describe "database constraints (they hold even if the model is bypassed)" do
    let!(:property) { build_property.tap(&:save!) }

    it "rejects a negative price" do
      expect { property.update_column(:price, -1) }.to raise_error(ActiveRecord::StatementInvalid)
    end

    it "rejects a discount that is not below the price" do
      expect { property.update_column(:discount_price, 900_000) }.to raise_error(ActiveRecord::StatementInvalid)
    end

    it "rejects an unknown listing type" do
      expect { property.update_column(:listing_type, "castle") }.to raise_error(ActiveRecord::StatementInvalid)
    end
  end

  it "removes its watchlist entries when deleted" do
    property = build_property.tap(&:save!)
    user = User.create!(email: "jane@example.com", name: "Jane", password: "password123")
    WatchlistItem.create!(user: user, property: property)

    expect { property.destroy! }.to change(WatchlistItem, :count).by(-1)
  end

  describe "#map_url" do
    it "pins the exact spot when the listing has coordinates" do
      property = build_property(latitude: -37.8236, longitude: 144.998)

      expect(property.map_url).to eq("https://www.google.com/maps/search/?api=1&query=-37.8236%2C144.998")
      expect(property.api_json["map_url"]).to eq(property.map_url)
    end

    it "searches the address when coordinates are missing" do
      property = build_property(address: "14 Lennox St", suburb_or_city: "Richmond")

      expect(property.map_url).to eq("https://www.google.com/maps/search/?api=1&query=14+Lennox+St%2C+Richmond")
    end

    it "searches the address when only one coordinate is set" do
      property = build_property(latitude: -37.8236, address: "1 A St", suburb_or_city: "Fitzroy")

      expect(property.map_url).to eq("https://www.google.com/maps/search/?api=1&query=1+A+St%2C+Fitzroy")
    end
  end
end
