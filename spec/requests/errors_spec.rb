require "rails_helper"

RSpec.describe "Error handling", type: :request do
  let(:json) { JSON.parse(response.body) }

  # The test environment shows Rails' debug error pages; render errors the way
  # production does (through config.exceptions_app) for these examples only.
  around do |example|
    env_config = Rails.application.env_config
    keys = %w[ action_dispatch.show_exceptions action_dispatch.show_detailed_exceptions ]
    original = env_config.slice(*keys)
    env_config["action_dispatch.show_exceptions"] = :all
    env_config["action_dispatch.show_detailed_exceptions"] = false
    example.run
  ensure
    keys.each { |key| original.key?(key) ? env_config[key] = original[key] : env_config.delete(key) }
  end

  it "answers an unknown route with the standard JSON 404" do
    get "/nope"

    expect(response).to have_http_status(:not_found)
    expect(response.media_type).to eq("application/json")
    expect(json["error"]["code"]).to eq("not_found")
  end

  it "answers a malformed JSON body with the standard JSON 400" do
    post "/users", params: "{bad", headers: { "CONTENT_TYPE" => "application/json" }

    expect(response).to have_http_status(:bad_request)
    expect(json["error"]["code"]).to eq("bad_request")
  end

  it "answers an unexpected error with a JSON 500 that does not leak the exception message" do
    env = Rack::MockRequest.env_for("/500")
    env["action_dispatch.exception"] = StandardError.new("secret database password")

    status, _headers, body = Rails.application.config.exceptions_app.call(env)
    text = +""
    body.each { |chunk| text << chunk }

    expect(status).to eq(500)
    expect(JSON.parse(text)["error"]["code"]).to eq("internal_error")
    expect(text).not_to include("secret")
  end
end
