module PropertyHelpers
  def listing_owner
    @listing_owner ||= User.create!(email: "agent@example.com", name: "Agent", password: "password123")
  end

  def create_property(**attributes)
    Property.create!({
      seller: listing_owner,
      contact_name: "Agent",
      contact_email: "agent@example.com",
      title: "Family home",
      description: "A nice place.",
      price: 800_000,
      rooms: 3,
      property_type: "house",
      listing_type: "sale",
      address: "1 Example St",
      suburb_or_city: "Richmond"
    }.merge(attributes))
  end
end
