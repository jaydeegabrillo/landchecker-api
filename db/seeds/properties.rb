# Sample listings around Melbourne, each with 0-4 photos. Listings with no
# photos show PropertyImage::PLACEHOLDER_URL in the API, on purpose.
#
# Photos come from picsum.photos: real pictures at fixed URLs (not of these
# exact properties). Rents are weekly. Re-running matches listings by title,
# so nothing is duplicated, and only adds photos to listings that have none.
john = User.find_by!(email: "john@example.com")
jane = User.find_by!(email: "jane@example.com")

# Who is selling, and how to reach them. A listing has a seller (the account that
# listed it, which sees it under "My listings") or, for an agency, none at all.
sellers = {
  john: { seller: john, contact_name: john.name, contact_email: john.email, contact_phone: "0412 345 678" },
  jane: { seller: jane, contact_name: jane.name, contact_email: jane.email, contact_phone: nil },
  agency: { seller: nil, contact_name: "Harbour & Co Realty", contact_email: "hello@harbourco.example",
            contact_phone: "03 9000 1234" }
}

# title, property_type, listing_type, status, price, discount_price, rooms, address, suburb, lat, lng, photos,
# seller (john when left out)
listings = [
  [ "Renovated family home near the park", "house", "sale", "available", 1_250_000, 1_195_000, 4, "14 Lennox St", "Richmond", -37.8236, 144.9980, 4 ],
  [ "City apartment with river views", "apartment", "rent", "available", 650, nil, 2, "88 Southbank Blvd", "Southbank", -37.8226, 144.9640, 3 ],
  [ "Modern townhouse close to schools", "townhouse", "sale", "under_offer", 980_000, nil, 3, "3/21 Glenferrie Rd", "Hawthorn", -37.8226, 145.0353, 3 ],
  [ "Compact unit for first home buyers", "unit", "sale", "sold", 520_000, nil, 1, "7/150 Sydney Rd", "Brunswick", -37.7670, 144.9600, 2 ],
  [ "Leafy house for rent", "house", "rent", "leased", 780, nil, 3, "40 Napier St", "Fitzroy", -37.7990, 144.9780, 2 ],
  [ "Vacant block ready to build", "land", "sale", "available", 450_000, nil, 0, "Lot 12 Ballarat Rd", "Footscray", -37.7950, 144.8890, 0, :agency ],
  [ "Beachside apartment with balcony", "apartment", "sale", "available", 890_000, 845_000, 2, "12/5 Acland St", "St Kilda", -37.8676, 144.9810, 4 ],
  [ "Victorian terrace with courtyard", "house", "sale", "available", 1_480_000, nil, 3, "22 Rathdowne St", "Carlton", -37.7963, 144.9700, 3 ],
  [ "Studio near the university", "apartment", "rent", "available", 420, 395, 1, "305/700 Swanston St", "Carlton", -37.8000, 144.9640, 1 ],
  [ "Family home with pool", "house", "sale", "available", 1_650_000, nil, 5, "9 Wattle Valley Rd", "Camberwell", -37.8380, 145.0700, 4 ],
  [ "Townhouse with rooftop terrace", "townhouse", "rent", "available", 950, nil, 3, "2/18 Chapel St", "Windsor", -37.8560, 144.9930, 3 ],
  [ "Quiet unit near the train", "unit", "rent", "available", 480, nil, 2, "4/33 Ormond Rd", "Elwood", -37.8830, 144.9850, 0 ],
  [ "Warehouse conversion loft", "apartment", "sale", "under_offer", 1_100_000, nil, 2, "1/77 Easey St", "Collingwood", -37.8010, 144.9890, 4 ],
  [ "Cottage with a big backyard", "house", "rent", "available", 720, 690, 2, "15 Albert St", "Brunswick East", -37.7710, 144.9780, 2 ],
  [ "Corner block with permits", "land", "sale", "available", 690_000, 650_000, 0, "Lot 3 Station St", "Box Hill", -37.8190, 145.1220, 1, :agency ],
  [ "Penthouse with city views", "apartment", "sale", "available", 2_350_000, nil, 3, "4501/1 Queensbridge Sq", "Southbank", -37.8230, 144.9600, 4 ],
  [ "Brick veneer home, renovator's dream", "house", "sale", "available", 760_000, nil, 3, "48 Gordon St", "Footscray", -37.7980, 144.8920, 0 ],
  [ "Light-filled townhouse", "townhouse", "sale", "sold", 1_050_000, nil, 3, "5/9 Hoddle St", "Abbotsford", -37.8040, 144.9970, 2 ],
  [ "Two-bedroom unit with garage", "unit", "sale", "available", 610_000, nil, 2, "2/40 Bell St", "Coburg", -37.7440, 144.9640, 2 ],
  [ "Furnished apartment, short walk to the beach", "apartment", "rent", "under_offer", 690, nil, 2, "8/2 Beach Rd", "Port Melbourne", -37.8410, 144.9410, 3 ],
  [ "Period home on a tree-lined street", "house", "rent", "available", 1_200, nil, 4, "31 Barkers Rd", "Kew", -37.8070, 145.0300, 3, :jane ],
  [ "Townhouse near the market", "townhouse", "rent", "leased", 820, nil, 3, "3/12 Elizabeth St", "Kensington", -37.7940, 144.9300, 1 ],
  [ "Low-maintenance unit for investors", "unit", "sale", "under_offer", 540_000, 525_000, 1, "11/88 High St", "Preston", -37.7420, 145.0040, 0, :jane ],
  [ "Acreage block with views", "land", "sale", "available", 1_200_000, nil, 0, "Lot 8 Ridge Rd", "Warrandyte", -37.7470, 145.2140, 2, :agency ]
]

listings.each do |title, property_type, listing_type, status, price, discount_price, rooms, address, suburb, latitude, longitude, photos, seller|
  seller_details = sellers.fetch(seller || :john)
  property = Property.find_or_create_by!(title: title) do |new_property|
    new_property.assign_attributes(
      **seller_details,
      description: "#{rooms.zero? ? 'A' : "#{rooms}-room"} #{property_type} in #{suburb}. #{title}.",
      property_type: property_type, listing_type: listing_type, status: status,
      price: price, discount_price: discount_price, rooms: rooms,
      address: address, suburb_or_city: suburb, latitude: latitude, longitude: longitude
    )
  end
  # Listings created before sellers and contact details existed catch up here.
  property.update!(seller_details)

  next if property.images.exists?

  slug = title.parameterize
  photos.times do |position|
    property.images.create!(
      url: "https://picsum.photos/seed/landchecker-#{slug}-#{position + 1}/800/600",
      alt_text: "#{title}, photo #{position + 1}",
      position: position
    )
  end
end

puts "Properties: #{Property.count} (#{PropertyImage.count} photos, #{Property.where.missing(:images).count} using the placeholder)"
puts "Jane's listings: #{jane.listings.count}; with no seller account: #{Property.where(seller_id: nil).count}"
