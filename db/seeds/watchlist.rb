# Jane has a few saved listings, so the watchlist screens have data.
jane = User.find_by!(email: "jane@example.com")

[
  "Renovated family home near the park",
  "City apartment with river views",
  "Beachside apartment with balcony"
].each do |title|
  jane.watchlist_items.find_or_create_by!(property: Property.find_by!(title: title))
end

puts "Jane's watchlist: #{jane.watchlist_items.count} properties"
