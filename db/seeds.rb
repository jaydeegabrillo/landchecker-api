# Sample data for local development. Load it with scripts/seed.ps1 (Windows) or
# scripts/seed.sh (Mac/Linux), or: docker compose run --rm web bin/rails db:seed
#
# Safe to run again: existing records are left alone, nothing is duplicated.
# Does nothing outside development, so test accounts never reach production.
return unless Rails.env.development?

DEV_PASSWORD = "password123".freeze

[
  { email: "jane@example.com", name: "Jane Doe" },
  { email: "john@example.com", name: "John Smith" }
].each do |attributes|
  user = User.find_or_create_by!(email: attributes[:email]) do |new_user|
    new_user.name = attributes[:name]
    new_user.password = DEV_PASSWORD
  end
  puts "User: #{user.email} (password: #{DEV_PASSWORD})"
end

# Sample listings around Melbourne, keyed by title so re-running does not duplicate them.
[
  { title: "Renovated family home near the park", property_type: "house", listing_type: "sale",
    price: 1_250_000, discount_price: 1_195_000, rooms: 4, address: "14 Lennox St", suburb_or_city: "Richmond",
    latitude: -37.8236, longitude: 144.9980, description: "Four bedrooms, north-facing garden, walk to trains." },
  { title: "City apartment with river views", property_type: "apartment", listing_type: "rent",
    price: 650, rooms: 2, address: "88 Southbank Blvd", suburb_or_city: "Southbank",
    latitude: -37.8226, longitude: 144.9640, description: "Weekly rent. Two bedrooms, gym and pool in the building." },
  { title: "Modern townhouse close to schools", property_type: "townhouse", listing_type: "sale",
    price: 980_000, rooms: 3, address: "3/21 Glenferrie Rd", suburb_or_city: "Hawthorn", status: "under_offer",
    latitude: -37.8226, longitude: 145.0353, description: "Three bedrooms, double garage, low-maintenance yard." },
  { title: "Compact unit for first home buyers", property_type: "unit", listing_type: "sale",
    price: 520_000, rooms: 1, address: "7/150 Sydney Rd", suburb_or_city: "Brunswick", status: "sold",
    latitude: -37.7670, longitude: 144.9600, description: "One bedroom, tram at the door." },
  { title: "Leafy house for rent", property_type: "house", listing_type: "rent",
    price: 780, rooms: 3, address: "40 Napier St", suburb_or_city: "Fitzroy", status: "leased",
    latitude: -37.7990, longitude: 144.9780, description: "Weekly rent. Three bedrooms, period features." },
  { title: "Vacant block ready to build", property_type: "land", listing_type: "sale",
    price: 450_000, rooms: 0, address: "Lot 12 Ballarat Rd", suburb_or_city: "Footscray",
    description: "Flat 500 m2 block, permits available." }
].each do |attributes|
  Property.find_or_create_by!(title: attributes[:title]) { |property| property.assign_attributes(attributes) }
end
puts "Properties: #{Property.count}"

jane = User.find_by!(email: "jane@example.com")
Property.where(title: [ "Renovated family home near the park", "City apartment with river views" ]).find_each do |property|
  jane.watchlist_items.find_or_create_by!(property: property)
end
puts "Jane's watchlist: #{jane.watchlist_items.count} properties"
