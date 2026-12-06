# A private stream for the logged-in person. Send them messages with
# `UserChannel.broadcast_to(user, payload)`. Anonymous visitors are rejected.
class UserChannel < ApplicationCable::Channel
  def subscribed
    return reject unless current_user

    stream_for current_user
  end
end
