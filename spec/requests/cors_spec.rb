require "rails_helper"

RSpec.describe "CORS", type: :request do
  let(:web_origin) { "http://localhost:5173" }

  it "lets the web app's origin call the API, including with an Authorization header" do
    options "/login", headers: {
      "Origin" => web_origin,
      "Access-Control-Request-Method" => "POST",
      "Access-Control-Request-Headers" => "authorization,content-type"
    }

    expect(response.headers["Access-Control-Allow-Origin"]).to eq(web_origin)
    expect(response.headers["Access-Control-Allow-Headers"].to_s.downcase).to include("authorization")
    expect(response.headers["Access-Control-Allow-Methods"]).to include("POST")
  end

  it "does not allow another origin" do
    options "/login", headers: {
      "Origin" => "http://evil.example",
      "Access-Control-Request-Method" => "POST"
    }

    expect(response.headers["Access-Control-Allow-Origin"]).to be_nil
  end

  it "lets the web app's JavaScript read Retry-After, which browsers hide unless it is exposed" do
    5.times do
      post "/login", params: { email: "nobody@example.com", password: "nope" }.to_json,
                     headers: { "Origin" => web_origin, "CONTENT_TYPE" => "application/json" }
    end
    post "/login", params: { email: "nobody@example.com", password: "nope" }.to_json,
                   headers: { "Origin" => web_origin, "CONTENT_TYPE" => "application/json" }

    expect(response).to have_http_status(:too_many_requests)
    expect(response.headers["Access-Control-Expose-Headers"].to_s.downcase).to include("retry-after")
  end

  it "adds the allow-origin header to real responses for the web origin, errors included" do
    post "/login", params: { email: "nobody@example.com", password: "nope" }.to_json,
                   headers: { "Origin" => web_origin, "CONTENT_TYPE" => "application/json" }

    expect(response).to have_http_status(:unauthorized)
    expect(response.headers["Access-Control-Allow-Origin"]).to eq(web_origin)
  end
end
