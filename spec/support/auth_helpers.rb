module AuthHelpers
  # "Bearer <jwt>" for a user, as sent in the Authorization header.
  def bearer_for(user)
    "Bearer #{AuthToken.issue(user).token}"
  end

  def auth_headers_for(user)
    { "Authorization" => bearer_for(user) }
  end
end
