# One JSON shape for every error the API returns:
#   { "error": { "code": "...", "message": "...", "details": { field => [messages] } } }
# `details` is only present for validation errors (422).
module ErrorRendering
  extend ActiveSupport::Concern

  # Raised when a signed-in person asks for something that is not theirs (403).
  class Forbidden < StandardError; end

  # Raised for a query parameter with a value we cannot use (400). The message is
  # shown to the client, so it names the parameter and never echoes the value.
  class BadRequest < StandardError; end

  included do
    rescue_from BadRequest do |error|
      render_error status: :bad_request, code: "bad_request", message: error.message
    end

    rescue_from ActiveRecord::RecordNotFound do
      render_error status: :not_found, code: "not_found", message: "Not found"
    end

    rescue_from ActionController::ParameterMissing do |error|
      render_error status: :bad_request, code: "bad_request",
                   message: "Missing or invalid parameter: #{error.param}"
    end

    rescue_from ActiveRecord::RecordInvalid do |error|
      render_validation_errors error.record
    end

    rescue_from Forbidden do |error|
      render_error status: :forbidden, code: "forbidden", message: error.message
    end

    rescue_from AuthToken::Error do |error|
      message = error.is_a?(AuthToken::Expired) ? "Token has expired" : "Token is invalid"
      render_unauthorized code: error.code, message: message
    end
  end

  private
    def render_error(status:, code:, message:, details: nil)
      body = { code: code, message: message }
      body[:details] = details if details

      render json: { error: body }, status: status
    end

    def render_unauthorized(code:, message:)
      response.set_header("WWW-Authenticate", "Bearer")
      render_error status: :unauthorized, code: code, message: message
    end

    # Retry-After is the length of the whole window: the latest the person has to
    # wait, since the cache does not tell us how much of the window is left.
    def render_rate_limited(retry_after:)
      response.set_header("Retry-After", retry_after.to_i.to_s)
      render_error status: :too_many_requests, code: "rate_limited", message: "Too many requests. Try again later."
    end

    def render_validation_errors(record)
      render_error status: :unprocessable_entity, code: "validation_failed",
                   message: "Validation failed", details: record.errors.to_hash
    end
end
