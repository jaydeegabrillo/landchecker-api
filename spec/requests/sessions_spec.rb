require "swagger_helper"

RSpec.describe "Sessions", type: :request do
  let(:user) { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }

  path "/login" do
    post "Log in" do
      tags "Sessions"
      description "Exchanges an email and password for a JWT valid for 24 hours. " \
                  "Send it on later requests as `Authorization: Bearer <token>`. " \
                  "Rate limited: after 10 attempts from one IP address, or 5 for one email, within " \
                  "3 minutes, further attempts get 429 until the window is over."
      consumes "application/json"
      produces "application/json"
      parameter name: :credentials, in: :body, required: true, schema: {
        type: :object,
        required: %w[ email password ],
        properties: {
          email: { type: :string, format: :email, example: "jane@example.com" },
          password: { type: :string, format: :password }
        }
      }

      response "200", "logged in" do
        schema "$ref" => "#/components/schemas/login_response"

        context "with the right email and password" do
          before { user }

          let(:credentials) { { email: "jane@example.com", password: "password123" } }

          run_test! do
            body = json_body
            expect(body["token_type"]).to eq("Bearer")
            expect(Time.iso8601(body["expires_at"])).to be_within(1.minute).of(24.hours.from_now)
            expect(body["user"].keys).to match_array(%w[ id email name created_at updated_at ])

            get "/users/#{user.id}", headers: { "Authorization" => "Bearer #{body['token']}" }
            expect(response).to have_http_status(:ok)
          end
        end

        context "with a differently-cased, space-padded email" do
          before { user }

          let(:credentials) { { email: "  JANE@Example.com ", password: "password123" } }

          run_test! { expect(json_body["user"]["id"]).to eq(user.id) }
        end
      end

      response "401", "wrong email or password" do
        schema "$ref" => "#/components/schemas/error"

        invalid_credentials = { "error" => { "code" => "invalid_credentials", "message" => "Invalid email or password" } }

        context "with a wrong password" do
          before { user }

          let(:credentials) { { email: "jane@example.com", password: "wrong-password" } }

          run_test! { expect(json_body).to eq(invalid_credentials) }
        end

        context "with an unknown email (same body, so it cannot be used to find accounts)" do
          let(:credentials) { { email: "nobody@example.com", password: "password123" } }

          run_test! { expect(json_body).to eq(invalid_credentials) }
        end
      end

      response "400", "the email or password is missing, empty or not a string" do
        schema "$ref" => "#/components/schemas/error"

        context "without a password" do
          let(:credentials) { { email: "jane@example.com" } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "without an email" do
          let(:credentials) { { password: "password123" } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "with an empty password" do
          let(:credentials) { { email: "jane@example.com", password: "" } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "with an object as the email" do
          let(:credentials) { { email: { "$ne" => nil }, password: "password123" } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "with an array as the password" do
          let(:credentials) { { email: "jane@example.com", password: [ "password123" ] } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "with a number as the password" do
          let(:credentials) { { email: "jane@example.com", password: 12_345_678 } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "with true as the password" do
          let(:credentials) { { email: "jane@example.com", password: true } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "with a number as the email" do
          let(:credentials) { { email: 12_345, password: "password123" } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end
      end

      response "429", "too many attempts; wait before trying again" do
        schema "$ref" => "#/components/schemas/error"
        header "Retry-After", schema: { type: :integer }, description: "At most this many seconds until you may try again"

        before do
          5.times do
            post "/login", params: { email: "jane@example.com", password: "wrong-password" }.to_json,
                           headers: { "CONTENT_TYPE" => "application/json" }
          end
        end

        let(:credentials) { { email: "jane@example.com", password: "wrong-password" } }

        run_test! do
          expect(json_body["error"]["code"]).to eq("rate_limited")
          expect(response.headers["Retry-After"]).to eq("180")
        end
      end
    end
  end

  describe "websocket cleanup on logout" do
    it "disconnects the person's open websockets, which may reconnect with a valid token" do
      bearer = bearer_for(user)

      expect { delete "/logout", headers: { "Authorization" => bearer } }
        .to have_broadcasted_to("action_cable/#{user.to_gid_param}")
        .with("type" => "disconnect", "reconnect" => true)
    end
  end

  path "/logout" do
    delete "Log out" do
      tags "Sessions"
      description "Revokes the token used for this request; it stops working immediately. " \
                  "Other tokens of the same person keep working."
      security [ { bearerAuth: [] } ]

      let(:issued) { AuthToken.issue(user) }
      let(:Authorization) { "Bearer #{issued.token}" }

      response "204", "logged out" do
        context "with a valid token" do
          run_test! do
            get "/users/#{user.id}", headers: { "Authorization" => "Bearer #{issued.token}" }

            expect(response).to have_http_status(:unauthorized)
            expect(json_body["error"]["code"]).to eq("invalid_token")
          end
        end

        context "when the same person holds another token" do
          let!(:other_bearer) { bearer_for(user) }

          run_test! do
            get "/users/#{user.id}", headers: { "Authorization" => other_bearer }

            expect(response).to have_http_status(:ok)
          end
        end
      end

      response "401", "the token is missing, invalid or already logged out" do
        schema "$ref" => "#/components/schemas/error"

        context "with no token" do
          let(:Authorization) { nil }

          run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
        end

        context "when the token was already logged out" do
          before { AuthToken.revoke(AuthToken.authenticate(issued.token)) }

          run_test! { expect(json_body["error"]["code"]).to eq("invalid_token") }
        end
      end
    end
  end
end
