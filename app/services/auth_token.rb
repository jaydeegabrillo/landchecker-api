# Issues and verifies the JWTs used to authenticate API requests.
#
# Tokens are signed with HS256 using a key derived from secret_key_base, last 24
# hours, and carry sub (user id), jti (unique id), ver (the user's token_version),
# iat and exp. A token is also rejected once its jti is in revoked_tokens (logout)
# or when its ver is no longer the user's token_version (password changed).
module AuthToken
  ALGORITHM = "HS256".freeze
  LIFETIME = 24.hours
  REQUIRED_CLAIMS = %w[ exp sub jti ver ].freeze

  Issued = Struct.new(:token, :jti, :expires_at)
  Claims = Struct.new(:user, :jti, :expires_at)

  class Error < StandardError
    def code = "invalid_token"
  end

  class Invalid < Error; end

  class Expired < Error
    def code = "token_expired"
  end

  class << self
    def issue(user)
      jti = SecureRandom.uuid
      issued_at = Time.current
      expires_at = Time.at((issued_at + LIFETIME).to_i)
      payload = { sub: user.id.to_s, jti: jti, ver: user.token_version, iat: issued_at.to_i, exp: expires_at.to_i }

      Issued.new(JWT.encode(payload, signing_key, ALGORITHM), jti, expires_at)
    end

    def authenticate(token)
      payload, = JWT.decode(token.to_s, signing_key, true, algorithm: ALGORITHM, required_claims: REQUIRED_CLAIMS)
      raise Invalid if RevokedToken.exists?(jti: payload["jti"])

      user = User.find_by(id: payload["sub"])
      raise Invalid unless user && payload["ver"] == user.token_version

      Claims.new(user, payload["jti"], Time.at(payload["exp"]))
    rescue JWT::ExpiredSignature
      raise Expired
    rescue JWT::DecodeError
      raise Invalid
    end

    # "Bearer <token>" (the scheme is case-insensitive) -> "<token>", or nil when
    # there is no Bearer token. Everything after the scheme is returned as is, so
    # a header holding several tokens simply fails verification later.
    def from_header(header)
      scheme, token = header.to_s.split(" ", 2)
      token.strip.presence if scheme&.casecmp?("Bearer") && token
    end

    def revoke(claims)
      RevokedToken.where(expires_at: ...Time.current).delete_all
      RevokedToken.find_or_create_by!(jti: claims.jti) { |revoked| revoked.expires_at = claims.expires_at }
    rescue ActiveRecord::RecordNotUnique
      nil # the same token was logged out concurrently; it is already revoked
    end

    private
      def signing_key
        Rails.application.key_generator.generate_key("auth-token", 32)
      end
  end
end
