# Thousands of generated listings around Melbourne, on top of the hand-written
# ones in properties.rb, so search, filters, paging and infinite scroll have
# real volume to work with.
#
# How many: 5,000 by default. Change it with SEED_PROPERTIES, e.g.
#   docker compose run --rm -e SEED_PROPERTIES=20000 web bin/rails db:seed
# (0 skips this file.)
#
# The data is the same on every run (a fixed random seed), and every listing has
# its own address, so re-running only adds listings that are missing. Rows are
# written in batches of 1,000 (insert_all) instead of one at a time, which takes
# seconds instead of minutes. Because insert_all skips model callbacks, the
# listings cache is cleared by hand at the end.
# The specs load this file several times; start from a clean definition each time.
Object.send(:remove_const, :BulkPropertySeeds) if defined?(BulkPropertySeeds)

module BulkPropertySeeds
  DEFAULT_COUNT = 5_000
  BATCH = 1_000

  # name, latitude, longitude
  SUBURBS = [
    [ "Richmond", -37.8230, 144.9980 ], [ "Southbank", -37.8230, 144.9640 ], [ "Hawthorn", -37.8220, 145.0350 ],
    [ "Brunswick", -37.7670, 144.9600 ], [ "Fitzroy", -37.7990, 144.9780 ], [ "Footscray", -37.7990, 144.8990 ],
    [ "St Kilda", -37.8680, 144.9810 ], [ "Carlton", -37.7990, 144.9670 ], [ "Camberwell", -37.8380, 145.0700 ],
    [ "Windsor", -37.8560, 144.9930 ], [ "Elwood", -37.8830, 144.9850 ], [ "Collingwood", -37.8020, 144.9880 ],
    [ "Box Hill", -37.8190, 145.1220 ], [ "Abbotsford", -37.8040, 144.9970 ], [ "Coburg", -37.7440, 144.9640 ],
    [ "Port Melbourne", -37.8410, 144.9410 ], [ "Kew", -37.8070, 145.0300 ], [ "Kensington", -37.7940, 144.9300 ],
    [ "Preston", -37.7420, 145.0040 ], [ "Warrandyte", -37.7470, 145.2140 ], [ "Northcote", -37.7700, 144.9990 ],
    [ "Thornbury", -37.7550, 145.0050 ], [ "Prahran", -37.8510, 144.9930 ], [ "South Yarra", -37.8380, 144.9920 ],
    [ "Toorak", -37.8410, 145.0130 ], [ "Malvern", -37.8620, 145.0290 ], [ "Brighton", -37.9060, 145.0000 ],
    [ "Caulfield", -37.8770, 145.0230 ], [ "Glen Waverley", -37.8780, 145.1650 ], [ "Doncaster", -37.7880, 145.1250 ],
    [ "Essendon", -37.7520, 144.9180 ], [ "Moonee Ponds", -37.7650, 144.9190 ], [ "Williamstown", -37.8580, 144.8970 ],
    [ "Yarraville", -37.8160, 144.8890 ], [ "Sunshine", -37.7880, 144.8320 ], [ "Werribee", -37.9000, 144.6610 ],
    [ "Frankston", -38.1430, 145.1260 ], [ "Dandenong", -37.9870, 145.2150 ], [ "Ringwood", -37.8150, 145.2290 ],
    [ "Heidelberg", -37.7570, 145.0670 ], [ "Docklands", -37.8150, 144.9460 ], [ "Melbourne", -37.8140, 144.9630 ]
  ].freeze

  STREETS = %w[
    Albert Victoria Station Church High Queen King George Park Gordon Elizabeth William Charles Smith
    Johnston Brunswick Lygon Chapel Glenferrie Burke Toorak Punt Sydney Nicholson Hoddle Bridge Union
    Wattle Acacia Banksia Grevillea Ironbark Riverside Hillside Orchard Melrose Fairview Rosebank
  ].freeze
  STREET_TYPES = %w[ St Rd Ave Pde Cres Ct Gr Tce Way Pl ].freeze

  ADJECTIVES = [ "Sunny", "Spacious", "Renovated", "Modern", "Charming", "Light-filled", "Stylish", "Quiet",
                 "Elegant", "Cosy", "Contemporary", "Classic", "Updated", "Private", "Bright", "Family-friendly" ].freeze
  FEATURES = [ "with garden", "near the train", "close to schools", "with city views", "near cafes",
               "with parking", "with courtyard", "near the park", "with balcony", "walk to shops",
               "with study", "near the beach", "with deck", "on a quiet street", "with garage" ].freeze

  # rooms range, sale price range, weekly rent range
  TYPES = {
    "house" => [ 2..6, 650_000..2_800_000, 450..1_600 ],
    "apartment" => [ 1..3, 350_000..1_600_000, 320..1_100 ],
    "townhouse" => [ 2..4, 600_000..1_700_000, 500..1_200 ],
    "unit" => [ 1..3, 350_000..950_000, 300..750 ],
    "land" => [ 0..0, 250_000..1_500_000, nil ]
  }.freeze
  TYPE_WEIGHTS = { "house" => 35, "apartment" => 30, "townhouse" => 15, "unit" => 15, "land" => 5 }.freeze

  # Fictional agencies: their listings have no seller account, only contact details.
  AGENCIES = [
    { contact_name: "Harbour & Co Realty", contact_email: "hello@harbourco.example", contact_phone: "03 9000 1234" },
    { contact_name: "Northside Property Group", contact_email: "sales@northside.example", contact_phone: "03 9000 5678" }
  ].freeze

  module_function

  def count
    Integer(ENV.fetch("SEED_PROPERTIES", DEFAULT_COUNT.to_s), 10)
  end

  def run(owners)
    return if count <= 0

    rng = Random.new(42)
    rows = Array.new(count) { |i| listing(i, rng, owners) }
    photos = rows.to_h { |row| [ row[:address], row.delete(:photos) ] }

    existing = Property.where(address: photos.keys).pluck(:address).to_set
    missing = rows.reject { |row| existing.include?(row[:address]) }

    missing.each_slice(BATCH) do |batch|
      inserted = Property.insert_all!(batch, returning: %w[ id address ])
      images = inserted.rows.flat_map do |id, address|
        Array.new(photos[address]) do |position|
          { property_id: id, position: position, alt_text: "Photo #{position + 1}",
            url: "https://picsum.photos/seed/lc-#{id}-#{position + 1}/800/600" }
        end
      end
      PropertyImage.insert_all!(images) if images.any?
    end

    PropertyCache.expire!
    puts "Generated listings: #{missing.size} added (#{count - missing.size} were already there)"
  end

  def listing(index, rng, owners)
    type = weighted(TYPE_WEIGHTS, rng)
    rooms_range, sale_range, rent_range = TYPES[type]
    listing_type = rent_range && rng.rand < 0.35 ? "rent" : "sale"
    rooms = rng.rand(rooms_range)
    suburb, lat, lng = SUBURBS[rng.rand(SUBURBS.size)]

    price = listing_type == "sale" ? round_to(rng.rand(sale_range), 5_000) : round_to(rng.rand(rent_range), 10)
    discount = rng.rand < 0.15 ? round_to(price * (1 - rng.rand(0.02..0.10)), listing_type == "sale" ? 5_000 : 5) : nil
    discount = nil if discount && discount >= price

    created = rng.rand(0.0..180.0).days.ago
    title = "#{ADJECTIVES.sample(random: rng)} #{rooms.zero? ? '' : "#{rooms}-bedroom "}#{type} #{FEATURES.sample(random: rng)}"

    # 85% are John's; the rest come from an agency, with no seller account.
    # (One random number either way, so the generated data stays the same.)
    seller = rng.rand < 0.85 ? owners.first : nil
    contact = if seller
      { contact_name: seller.name, contact_email: seller.email, contact_phone: nil }
    else
      AGENCIES[index % AGENCIES.size]
    end

    {
      seller_id: seller&.id,
      **contact,
      title: title,
      description: "#{title} in #{suburb}. Generated sample listing ##{index + 1}.",
      property_type: type,
      listing_type: listing_type,
      status: status_for(listing_type, rng),
      price: price,
      discount_price: discount,
      rooms: rooms,
      # The index makes every address unique, so a re-run can tell what is already there.
      address: "#{index + 1} #{STREETS.sample(random: rng)} #{STREET_TYPES.sample(random: rng)}",
      suburb_or_city: suburb,
      latitude: (lat + rng.rand(-0.015..0.015)).round(6),
      longitude: (lng + rng.rand(-0.015..0.015)).round(6),
      created_at: created,
      updated_at: created,
      photos: rng.rand < 0.2 ? 0 : rng.rand(1..4) # some use the placeholder image
    }
  end

  # A sale ends as sold, a rental as leased (the model's rule).
  def status_for(listing_type, rng)
    roll = rng.rand
    return "available" if roll < 0.7
    return "under_offer" if roll < 0.85

    listing_type == "sale" ? "sold" : "leased"
  end

  def weighted(weights, rng)
    pick = rng.rand(weights.values.sum)
    weights.each { |value, weight| return value if (pick -= weight) < 0 }
  end

  def round_to(number, step) = (number.to_f / step).round * step
end

BulkPropertySeeds.run([ User.find_by!(email: "john@example.com") ])
