require "rails_helper"

RSpec.describe "API docs", type: :request do
  let(:document) { YAML.safe_load(response.body) }

  it "serves the OpenAPI document listing /up" do
    get "/api-docs/v1/swagger.yaml"

    expect(response).to have_http_status(:ok)
    expect(document["paths"]).to have_key("/up")
  end

  it "lists the local server so Try it out hits the running API" do
    get "/api-docs/v1/swagger.yaml"

    expect(document["servers"].first["url"]).to eq("http://localhost:3000")
  end

  it "serves the Swagger UI page" do
    get "/api-docs/index.html"

    expect(response).to have_http_status(:ok)
  end
end
