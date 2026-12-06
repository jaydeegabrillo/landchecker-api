require "rails_helper"

GENERATED_FOR_SPECS = 60 unless defined?(GENERATED_FOR_SPECS)

# The seed files only run in development; pretend we are there for these checks.
# The generated listings are cut down to GENERATED_FOR_SPECS so the specs stay fast.
RSpec.describe "db/seeds.rb" do
  let(:generated_count) { GENERATED_FOR_SPECS }

  around do |example|
    previous = ENV["SEED_PROPERTIES"]
    ENV["SEED_PROPERTIES"] = GENERATED_FOR_SPECS.to_s
    example.run
  ensure
    ENV["SEED_PROPERTIES"] = previous
  end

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

  it "gives Jane a few listings of her own, some listings no seller, and everyone contact details" do
    run_seeds

    expect(User.find_by(email: "jane@example.com").listings.pluck(:title))
      .to contain_exactly("Period home on a tree-lined street", "Low-maintenance unit for investors")
    expect(Property.where(seller_id: nil)).to exist
    expect(Property.where(seller_id: nil).distinct.pluck(:contact_name)).to include("Harbour & Co Realty")
    expect(Property.where(contact_name: nil).or(Property.where(contact_email: nil, contact_phone: nil))).not_to exist
  end

  it "adds the requested number of generated listings, all passing the model's rules" do
    run_seeds

    generated = Property.where("description LIKE ?", "%Generated sample listing%")
    expect(generated.count).to eq(generated_count)
    # insert_all skips validations, so check them here.
    invalid = generated.includes(:images).reject(&:valid?)
    expect(invalid.map { |p| [ p.id, p.errors.full_messages ] }).to eq([])
    expect(generated.distinct.count(:suburb_or_city)).to be > 10
  end

  it "adds more generated listings when asked for more, keeping the first ones" do
    run_seeds
    first = Property.order(:id).pluck(:address)

    ENV["SEED_PROPERTIES"] = (generated_count + 15).to_s
    run_seeds

    expect(Property.count).to eq(first.size + 15)
    expect(Property.order(:id).limit(first.size).pluck(:address)).to eq(first)
  end

  it "clears the listings cache, since insert_all skips the models' callbacks" do
    before = PropertyCache.version
    run_seeds
    expect(PropertyCache.version).not_to eq(before)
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
