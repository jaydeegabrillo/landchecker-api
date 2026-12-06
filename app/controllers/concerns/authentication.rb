# Every action requires a valid Bearer token unless it opts out with
# `skip_before_action :authenticate!`. That keeps new endpoints private by default.
module Authentication
  extend ActiveSupport::Concern

  included do
    before_action :authenticate!
  end

  private
    def authenticate!
      token = AuthToken.from_header(request.authorization)
      return render_unauthorized(code: "unauthenticated", message: "Authentication required") unless token

      @current_claims = AuthToken.authenticate(token)
    end

    def current_claims
      @current_claims
    end

    def current_user
      current_claims.user
    end

    # People can only touch their own account. Any other id is 403 whether or
    # not it exists, so ids cannot be probed.
    def authorize_self!
      return if params[:id].to_s == current_user.id.to_s

      raise ErrorRendering::Forbidden, "You can only access your own account"
    end
end
