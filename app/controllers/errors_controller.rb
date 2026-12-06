# Renders errors that happen outside a controller action (unknown routes,
# malformed JSON, unexpected failures) in the standard error shape. Wired up as
# `config.exceptions_app`; Rails sets the path to the status code (e.g. "/404").
class ErrorsController < ActionController::API
  include ErrorRendering

  wrap_parameters false

  def show
    status = request.path_info.delete_prefix("/").to_i
    status = 500 unless (400..599).cover?(status)

    case status
    when 404 then render_error status: status, code: "not_found", message: "Not found"
    when 500..599 then render_error status: status, code: "internal_error", message: "Something went wrong"
    else render_error status: status, code: "bad_request", message: "Bad request"
    end
  end
end
