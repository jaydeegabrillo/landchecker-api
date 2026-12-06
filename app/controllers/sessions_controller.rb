class SessionsController < ApplicationController
  skip_before_action :authenticate!, only: :create

  # Stops password guessing. One limit per IP address, and one per email so that
  # a guesser who rotates addresses still hits a wall. Counts live in Rails.cache
  # (Solid Cache in production, so every server process shares them).
  LOGIN_WINDOW = 3.minutes

  rate_limit to: 10, within: LOGIN_WINDOW, only: :create, name: "login-ip",
             with: -> { render_rate_limited(retry_after: LOGIN_WINDOW) }
  rate_limit to: 5, within: LOGIN_WINDOW, only: :create, name: "login-email",
             by: -> { Digest::SHA256.hexdigest(params[:email].to_s.strip.downcase) },
             with: -> { render_rate_limited(retry_after: LOGIN_WINDOW) }

  def create
    # expect() rejects missing, empty, array and object values with a 400, but it
    # lets numbers and true through, so check for text before the lookup below.
    email, password = params.expect(:email, :password)
    unless email.is_a?(String) && password.is_a?(String)
      return render_error(status: :bad_request, code: "bad_request", message: "email and password must be strings")
    end

    user = User.authenticate_by(email: email, password: password)
    # One message for "no such email" and "wrong password" so accounts cannot be
    # discovered by trying emails.
    return render_error(status: :unauthorized, code: "invalid_credentials", message: "Invalid email or password") unless user

    issued = AuthToken.issue(user)
    render json: { token: issued.token, token_type: "Bearer", expires_at: issued.expires_at.iso8601, user: user }
  end

  def destroy
    AuthToken.revoke(current_claims)
    ApplicationCable::Connection.disconnect(current_user)
    head :no_content
  end
end
