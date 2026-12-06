require "rails_helper"

# The seed files only run in development; pretend we are there for these checks.
RSpec.describe "db/seeds.rb" do
  def run_seeds
    allow(Rails.env).to receive(:development?).and_return(true)
    expect { load Rails.root.join("db/seeds.rb") }.to output.to_stdout
  end

  it "creates the sample users, listings with images, and a watchlist" do
    run_seeds

    expect(User.pluck(:email)).to include("jane@example.com", "john@example.com")
    expect(Property.count).to be >= 20
    expect(Property.distinct.pluck(:listing_type)).to match_array(%w[ sale rent ])
    expect(Property.distinct.pluck(:status)).to match_array(%w[ available under_offer sold leased ])
    expect(PropertyImage.count).to be > Property.count
    expect(Property.where.missing(:images)).to exist # some show the placeholder
    expect(User.find_by(email: "jane@example.com").watchlist_items).to exist
  end

  it "can run again without duplicating anything" do
    run_seeds
    counts = [ User.count, Property.count, PropertyImage.count, WatchlistItem.count ]

    run_seeds

    expect([ User.count, Property.count, PropertyImage.count, WatchlistItem.count ]).to eq(counts)
  end

  it "does nothing outside development" do
    expect { load Rails.root.join("db/seeds.rb") }.not_to change(Property, :count)
  end
end
