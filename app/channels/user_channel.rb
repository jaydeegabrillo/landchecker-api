# A private stream for the logged-in person. Send them messages with
# `UserChannel.broadcast_to(user, payload)`.
class UserChannel < ApplicationCable::Channel
  def subscribed
    stream_for current_user
  end
end
