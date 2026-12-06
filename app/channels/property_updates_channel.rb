# Public: price, discount and status changes to any listing, for everyone
# browsing, logged in or not. Messages match the web app's PropertyUpdate:
#   { "id": 5, "discount_price": 720.0, "status": "under_offer", "changed_at": "..." }
# (only the fields that changed are present).
class PropertyUpdatesChannel < ApplicationCable::Channel
  STREAM = "property_updates".freeze

  def self.broadcast_change(property)
    changes = property.saved_changes.slice("price", "discount_price", "status")
    return if changes.empty?

    message = { id: property.id, changed_at: Time.current.iso8601 }
    changes.each { |name, (_before, after)| message[name] = after.is_a?(BigDecimal) ? after.to_f : after }
    ActionCable.server.broadcast(STREAM, message)
  end

  def subscribed
    stream_from STREAM
  end
end
