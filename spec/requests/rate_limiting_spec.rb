require "rails_helper"

# Behaviour of the limits on POST /login and POST /users. The 429 responses are
# also documented in sessions_spec.rb and users_spec.rb (Swagger).
RSpec.describe "Rate limiting", type: :request do
  def login(email: "jane@example.com", ip: "10.0.0.1")
    post "/login", params: { email: email, password: "wrong-password" }.to_json,
                   headers: { "CONTENT_TYPE" => "application/json", "REMOTE_ADDR" => ip }
  end

  def sign_up(email, ip: "10.0.0.1")
    post "/users", params: { user: { email: email, name: "Someone", password: "password123" } }.to_json,
                   headers: { "CONTENT_TYPE" => "application/json", "REMOTE_ADDR" => ip }
  end

  describe "POST /login" do
    it "allows 10 attempts from one address in 3 minutes, then answers 429 in the standard error shape" do
      10.times do |i|
        login(email: "person#{i}@example.com")
        expect(response).to have_http_status(:unauthorized)
      end

      login(email: "person-last@example.com")

      expect(response).to have_http_status(:too_many_requests)
      expect(json_body).to eq("error" => { "code" => "rate_limited", "message" => "Too many requests. Try again later." })
      expect(response.headers["Retry-After"]).to eq("180")
    end

    it "allows 5 attempts for one email in 3 minutes whatever the address, then answers 429" do
      5.times do |i|
        login(ip: "10.0.1.#{i}")
        expect(response).to have_http_status(:unauthorized)
      end

      login(ip: "10.0.1.99")
      expect(response).to have_http_status(:too_many_requests)

      login(email: "someone.else@example.com", ip: "10.0.1.99")
      expect(response).to have_http_status(:unauthorized)
    end

    it "counts an email the same way whatever its case or padding" do
      5.times { login(email: "jane@example.com") }

      login(email: "  JANE@Example.com ")

      expect(response).to have_http_status(:too_many_requests)
    end

    it "does not check the password of a blocked attempt, so it cannot succeed once the limit is hit" do
      User.create!(email: "jane@example.com", name: "Jane", password: "password123")
      5.times { login }

      post "/login", params: { email: "jane@example.com", password: "password123" }.to_json,
                     headers: { "CONTENT_TYPE" => "application/json", "REMOTE_ADDR" => "10.0.0.1" }

      expect(response).to have_http_status(:too_many_requests)
      expect(json_body).not_to have_key("token")
    end

    it "does not block a different address" do
      11.times { |i| login(email: "person#{i}@example.com", ip: "10.0.2.1") }
      expect(response).to have_http_status(:too_many_requests)

      login(email: "fresh@example.com", ip: "10.0.2.2")

      expect(response).to have_http_status(:unauthorized)
    end

    it "starts counting again once the 3 minutes are over" do
      11.times { |i| login(email: "person#{i}@example.com") }
      expect(response).to have_http_status(:too_many_requests)

      travel_to(181.seconds.from_now) { login(email: "after@example.com") }

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe "POST /users" do
    it "allows 10 sign-ups from one address in an hour, then answers 429 and creates nothing" do
      10.times do |i|
        sign_up("new#{i}@example.com")
        expect(response).to have_http_status(:created)
      end

      sign_up("one-too-many@example.com")

      expect(response).to have_http_status(:too_many_requests)
      expect(json_body["error"]["code"]).to eq("rate_limited")
      expect(response.headers["Retry-After"]).to eq("3600")
      expect(User.exists?(email: "one-too-many@example.com")).to be(false)
    end

    it "does not block a different address" do
      11.times { |i| sign_up("new#{i}@example.com", ip: "10.0.3.1") }

      sign_up("elsewhere@example.com", ip: "10.0.3.2")

      expect(response).to have_http_status(:created)
    end
  end

  describe "everything else" do
    it "is not limited: a signed-in person can read their account many times" do
      user = User.create!(email: "jane@example.com", name: "Jane", password: "password123")
      headers = auth_headers_for(user).merge("REMOTE_ADDR" => "10.0.4.1")

      30.times { get "/users/#{user.id}", headers: headers }

      expect(response).to have_http_status(:ok)
    end
  end
end
