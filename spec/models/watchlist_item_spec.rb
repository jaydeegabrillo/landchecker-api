require "rails_helper"

RSpec.describe WatchlistItem, type: :model do
  let(:user) { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }
  let(:other_owner) { User.create!(email: "agent@example.com", name: "Agent", password: "password123") }
  let(:property) do
    Property.create!(seller: other_owner, contact_name: "Agent", contact_email: "agent@example.com", title: "Flat", price: 500, rooms: 1, property_type: "apartment",
                     listing_type: "rent", address: "1 Lane", suburb_or_city: "Fitzroy")
  end

  it "links a person to a saved property" do
    item = WatchlistItem.create!(user: user, property: property)

    expect(user.watchlist_items).to eq([ item ])
    expect(user.watchlisted_properties).to eq([ property ])
    expect(property.watchlist_items).to eq([ item ])
  end

  it "requires a user and a property" do
    item = WatchlistItem.new

    expect(item).not_to be_valid
    expect(item.errors.attribute_names).to include(:user, :property)
  end

  it "lets a person save the same property only once" do
    WatchlistItem.create!(user: user, property: property)
    duplicate = WatchlistItem.new(user: user, property: property)

    expect(duplicate).not_to be_valid
    expect(duplicate.errors[:property_id]).to include("is already in the watchlist")
  end

  it "has a unique index behind that rule, for two saves racing each other" do
    WatchlistItem.create!(user: user, property: property)

    expect { WatchlistItem.new(user: user, property: property).save!(validate: false) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "is removed when the person deletes their account" do
    WatchlistItem.create!(user: user, property: property)

    expect { user.destroy! }.to change(WatchlistItem, :count).by(-1)
    expect(Property.exists?(property.id)).to be(true)
  end
end
