module PropertyHelpers
  def create_property(**attributes)
    Property.create!({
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
