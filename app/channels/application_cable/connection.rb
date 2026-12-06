module ApplicationCable
  # Websocket connections are authenticated with the same JWT as the HTTP API.
  # Browsers cannot set headers on a WebSocket, so the token is read from
  # `?token=` (Rails already filters `token` from the logs); other clients may
  # send an `Authorization: Bearer` header instead.
  #
  # The token is only checked when the socket opens; an open socket stays open
  # after its token expires.
  #
  # No token at all is allowed: the visitor is anonymous (current_user nil) and
  # can only use public channels (PropertyUpdatesChannel). A token that is sent
  # but invalid, expired or revoked is still rejected.
  class Connection < ActionCable::Connection::Base
    # Keep this the only identifier: ActionCable can only disconnect a
    # connection when given all of its identifiers.
    identified_by :current_user

    # Closes every open socket of a person (logout, account deletion). With
    # reconnect: true their client may reconnect, which a still-valid token
    # allows; with reconnect: false it is told to stop.
    def self.disconnect(user, reconnect: true)
      ActionCable.server.remote_connections.where(current_user: user).disconnect(reconnect: reconnect)
    end

    def connect
      self.current_user = authenticated_user
    end

    private
      def authenticated_user
        return nil if token.blank?

        AuthToken.authenticate(token).user
      rescue AuthToken::Error
        reject_unauthorized_connection
      end

      def token
        request.params[:token].presence || AuthToken.from_header(request.authorization)
      end
  end
end
