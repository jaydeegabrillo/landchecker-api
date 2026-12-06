require "swagger_helper"

RSpec.describe "Users", type: :request do
  path "/users" do
    post "Sign up" do
      tags "Users"
      description "Creates an account. Public: no token needed. It does not log the person in; call POST /login next. " \
                  "Rate limited: 10 sign-ups per hour from one IP address, then 429."
      consumes "application/json"
      produces "application/json"
      parameter name: :body, in: :body, required: true, schema: {
        type: :object,
        required: %w[ user ],
        properties: {
          user: {
            type: :object,
            required: %w[ email name password ],
            properties: {
              email: { type: :string, format: :email, example: "jane@example.com" },
              name: { type: :string, maxLength: 100, example: "Jane Doe" },
              password: { type: :string, format: :password, minLength: 8, maxLength: 72 }
            }
          }
        }
      }

      response "201", "account created" do
        schema "$ref" => "#/components/schemas/user"

        let(:body) { { user: { email: "  Jane@Example.com ", name: "Jane", password: "password123" } } }

        run_test! do |response|
          json = JSON.parse(response.body)
          expect(json["email"]).to eq("jane@example.com")
          expect(json.keys).to match_array(%w[ id email name created_at updated_at ])
          expect(response.body).not_to include("password")
        end
      end

      response "422", "validation failed" do
        schema "$ref" => "#/components/schemas/validation_error"

        context "with a blank name, a short password and a bad email" do
          let(:body) { { user: { email: "nope", name: "", password: "short" } } }

          run_test! do |response|
            error = JSON.parse(response.body)["error"]
            expect(error["code"]).to eq("validation_failed")
            expect(error["details"].keys).to include("email", "name", "password")
          end
        end

        context "with an email that already exists in a different case" do
          before { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }

          let(:body) { { user: { email: "JANE@example.com", name: "Other", password: "password123" } } }

          run_test! do |response|
            expect(JSON.parse(response.body)["error"]["details"]["email"]).to include("has already been taken")
          end
        end

        context "when the unique index rejects a racing duplicate" do
          before { allow_any_instance_of(User).to receive(:save!).and_raise(ActiveRecord::RecordNotUnique) }

          let(:body) { { user: { email: "race@example.com", name: "Race", password: "password123" } } }

          run_test! do |response|
            expect(JSON.parse(response.body)["error"]["details"]["email"]).to include("has already been taken")
          end
        end
      end

      response "400", "the body is missing the user object, or a field is not a string" do
        schema "$ref" => "#/components/schemas/error"

        context "with an empty object" do
          let(:body) { {} }

          run_test! do |response|
            expect(JSON.parse(response.body)["error"]["code"]).to eq("bad_request")
          end
        end

        context "with a number as the password" do
          let(:body) { { user: { email: "jane@example.com", name: "Jane", password: 12_345_678 } } }

          run_test! do
            expect(json_body["error"]["code"]).to eq("bad_request")
            expect(User.exists?(email: "jane@example.com")).to be(false)
          end
        end

        context "with true as the password" do
          let(:body) { { user: { email: "jane@example.com", name: "Jane", password: true } } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "with an array as the password" do
          let(:body) { { user: { email: "jane@example.com", name: "Jane", password: [ "password123" ] } } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "with an object as the name" do
          let(:body) { { user: { email: "jane@example.com", name: { "first" => "Jane" }, password: "password123" } } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "with a flat body instead of a user object" do
          let(:body) { { email: "jane@example.com", name: "Jane", password: "password123" } }

          run_test! do |response|
            expect(JSON.parse(response.body)["error"]["code"]).to eq("bad_request")
          end
        end
      end

      response "429", "too many sign-ups from this IP address; wait before trying again" do
        schema "$ref" => "#/components/schemas/error"
        header "Retry-After", schema: { type: :integer }, description: "At most this many seconds until you may try again"

        before do
          10.times do |i|
            post "/users", params: { user: { email: "bulk#{i}@example.com", name: "Bulk", password: "password123" } }.to_json,
                           headers: { "CONTENT_TYPE" => "application/json" }
          end
        end

        let(:body) { { user: { email: "one-too-many@example.com", name: "Bulk", password: "password123" } } }

        run_test! do
          expect(json_body["error"]["code"]).to eq("rate_limited")
          expect(response.headers["Retry-After"]).to eq("3600")
        end
      end
    end
  end

  describe "websocket cleanup on account deletion" do
    it "disconnects the person's open websockets and tells them not to reconnect" do
      user = User.create!(email: "jane@example.com", name: "Jane", password: "password123")
      bearer = bearer_for(user)
      stream = "action_cable/#{user.to_gid_param}"

      expect { delete "/users/#{user.id}", headers: { "Authorization" => bearer } }
        .to have_broadcasted_to(stream).with("type" => "disconnect", "reconnect" => false)
    end
  end

  describe "websocket cleanup on password change" do
    let(:user) { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }
    let(:stream) { "action_cable/#{user.to_gid_param}" }
    let(:json_headers) { auth_headers_for(user).merge("CONTENT_TYPE" => "application/json") }

    it "disconnects the person's open websockets, which cannot come back with the old token" do
      expect { patch "/users/#{user.id}", params: { user: { password: "new-password-456" } }.to_json, headers: json_headers }
        .to have_broadcasted_to(stream).with("type" => "disconnect", "reconnect" => true)
    end

    it "leaves the websockets alone when something else changes" do
      expect { patch "/users/#{user.id}", params: { user: { name: "Jane Q" } }.to_json, headers: json_headers }
        .not_to have_broadcasted_to(stream)
    end
  end

  path "/users/{id}" do
    parameter name: :id, in: :path, type: :integer, required: true, description: "Your own user id"

    let(:user) { User.create!(email: "jane@example.com", name: "Jane", password: "password123") }
    let(:other) { User.create!(email: "other@example.com", name: "Other", password: "password123") }
    let(:id) { user.id }
    let(:issued) { AuthToken.issue(user) }
    let(:Authorization) { "Bearer #{issued.token}" }

    forbidden_body = { "error" => { "code" => "forbidden", "message" => "You can only access your own account" } }

    get "Show a user" do
      tags "Users"
      description "Returns your own account. Any other id is 403, whether or not it exists."
      produces "application/json"
      security [ { bearerAuth: [] } ]

      response "200", "the user" do
        schema "$ref" => "#/components/schemas/user"

        context "with a valid token" do
          run_test! do |response|
            expect(JSON.parse(response.body)["id"]).to eq(user.id)
          end
        end

        context "with a lowercase bearer scheme" do
          let(:Authorization) { "bearer #{issued.token}" }

          run_test!
        end
      end

      response "401", "the token is missing, invalid, expired or revoked" do
        schema "$ref" => "#/components/schemas/error"

        context "with no Authorization header" do
          let(:Authorization) { nil }

          run_test! do
            expect(json_body["error"]["code"]).to eq("unauthenticated")
            expect(response.headers["WWW-Authenticate"]).to eq("Bearer")
          end
        end

        context "with a garbage token" do
          let(:Authorization) { "Bearer garbage" }

          run_test! do
            expect(json_body["error"]["code"]).to eq("invalid_token")
            expect(response.headers["WWW-Authenticate"]).to eq("Bearer")
          end
        end

        context "with an expired token" do
          before do
            issued
            travel_to 25.hours.from_now
          end

          run_test! { expect(json_body["error"]["code"]).to eq("token_expired") }
        end

        context "with a revoked token" do
          before { AuthToken.revoke(AuthToken.authenticate(issued.token)) }

          run_test! { expect(json_body["error"]["code"]).to eq("invalid_token") }
        end

        context "with a Basic authorization header" do
          let(:Authorization) { "Basic dXNlcjpwYXNz" }

          run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
        end

        context "with Bearer but no token" do
          let(:Authorization) { "Bearer" }

          run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
        end

        context "with two tokens after Bearer" do
          let(:Authorization) { "Bearer a b" }

          run_test! { expect(json_body["error"]["code"]).to eq("invalid_token") }
        end
      end

      response "403", "the id is not yours" do
        schema "$ref" => "#/components/schemas/error"

        context "with another person's id" do
          let(:id) { other.id }

          run_test! { expect(json_body).to eq(forbidden_body) }
        end

        context "with an id that does not exist" do
          let(:id) { 999_999 }

          run_test! { expect(json_body).to eq(forbidden_body) }
        end

        context "with the id 0" do
          let(:id) { 0 }

          run_test! { expect(json_body).to eq(forbidden_body) }
        end

        context "with a non-numeric id" do
          let(:id) { "abc" }

          run_test! { expect(json_body).to eq(forbidden_body) }
        end
      end
    end

    patch "Update a user" do
      tags "Users"
      description "Updates your own name, email and/or password. Send only the fields to change. " \
                  "Every field must be a string (otherwise 400). Changing the password signs you out " \
                  "on every device, including the token used for this request: log in again with the new password."
      consumes "application/json"
      produces "application/json"
      security [ { bearerAuth: [] } ]
      parameter name: :body, in: :body, required: true, schema: {
        type: :object,
        required: %w[ user ],
        properties: {
          user: {
            type: :object,
            properties: {
              email: { type: :string, format: :email },
              name: { type: :string, maxLength: 100 },
              password: { type: :string, format: :password, minLength: 8, maxLength: 72 }
            }
          }
        }
      }

      response "200", "updated" do
        schema "$ref" => "#/components/schemas/user"

        context "changing the name" do
          let(:body) { { user: { name: "Jane Q" } } }

          run_test! do |response|
            expect(JSON.parse(response.body)["name"]).to eq("Jane Q")
            expect(user.reload.name).to eq("Jane Q")

            get "/users/#{user.id}", headers: { "Authorization" => "Bearer #{issued.token}" }
            expect(response).to have_http_status(:ok)
          end
        end

        context "changing the password (this signs the person out of every device)" do
          let(:body) { { user: { password: "new-password-456" } } }

          run_test! do
            expect(User.authenticate_by(email: "jane@example.com", password: "new-password-456")).to eq(user)
            expect(User.authenticate_by(email: "jane@example.com", password: "password123")).to be_nil

            get "/users/#{user.id}", headers: { "Authorization" => "Bearer #{issued.token}" }
            expect(response).to have_http_status(:unauthorized)
            expect(json_body["error"]["code"]).to eq("invalid_token")

            post "/login", params: { email: "jane@example.com", password: "new-password-456" }.to_json,
                           headers: { "CONTENT_TYPE" => "application/json" }
            expect(response).to have_http_status(:ok)
            get "/users/#{user.id}", headers: { "Authorization" => "Bearer #{json_body['token']}" }
            expect(response).to have_http_status(:ok)
          end
        end
      end

      response "422", "validation failed" do
        schema "$ref" => "#/components/schemas/validation_error"

        context "with an invalid email" do
          let(:body) { { user: { email: "nope" } } }

          run_test! { expect(json_body["error"]["details"].keys).to eq([ "email" ]) }
        end

        context "with an email another person already uses, in a different case" do
          before { other }

          let(:body) { { user: { email: "OTHER@example.com" } } }

          run_test! { expect(json_body["error"]["details"]["email"]).to include("has already been taken") }
        end

        context "with a password shorter than 8 characters" do
          let(:body) { { user: { password: "short" } } }

          run_test! { expect(json_body["error"]["details"].keys).to eq([ "password" ]) }
        end

        context "with a password longer than 72 bytes" do
          let(:body) { { user: { password: "a" * 73 } } }

          run_test! { expect(json_body["error"]["details"].keys).to eq([ "password" ]) }
        end

        context "with a blank password" do
          let(:body) { { user: { password: "" } } }

          run_test! do
            expect(json_body["error"]["details"].keys).to eq([ "password" ])
            expect(User.authenticate_by(email: "jane@example.com", password: "password123")).to eq(user)
          end
        end

        # null is "no value", not a wrong type: it stays a field-level validation error.
        context "with a null password" do
          let(:body) { { user: { password: nil } } }

          run_test! do
            expect(json_body["error"]["details"].keys).to eq([ "password" ])
            expect(User.authenticate_by(email: "jane@example.com", password: "password123")).to eq(user)
          end
        end
      end

      response "400", "the body has no user object, or a field is not a string" do
        schema "$ref" => "#/components/schemas/error"

        context "with an empty object" do
          let(:body) { {} }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        context "with a number as the password" do
          let(:body) { { user: { password: 12_345_678 } } }

          run_test! do
            expect(json_body["error"]["code"]).to eq("bad_request")
            expect(User.authenticate_by(email: "jane@example.com", password: "password123")).to eq(user)
          end
        end

        context "with true as the password" do
          let(:body) { { user: { password: true } } }

          run_test! { expect(json_body["error"]["code"]).to eq("bad_request") }
        end

        # Next to a valid field, params.expect drops a wrong-typed one silently, so
        # the request used to answer 200 with part of it ignored.
        context "with an array as the password next to a valid name" do
          let(:body) { { user: { name: "Jane Q", password: [ "new-password-456" ] } } }

          run_test! do
            expect(json_body["error"]["code"]).to eq("bad_request")
            expect(user.reload.name).to eq("Jane")
            expect(User.authenticate_by(email: "jane@example.com", password: "password123")).to eq(user)
          end
        end

        context "with an object as the name next to a valid email" do
          let(:body) { { user: { name: { "first" => "Jane" }, email: "jane.new@example.com" } } }

          run_test! do
            expect(json_body["error"]["code"]).to eq("bad_request")
            expect(user.reload.email).to eq("jane@example.com")
          end
        end
      end

      response "403", "the id is not yours" do
        schema "$ref" => "#/components/schemas/error"

        let(:id) { other.id }
        let(:body) { { user: { name: "Hacked" } } }

        run_test! do
          expect(json_body).to eq(forbidden_body)
          expect(other.reload.name).to eq("Other")
        end
      end

      response "401", "the token is missing, invalid, expired or revoked" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { nil }
        let(:body) { { user: { name: "Nobody" } } }

        run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
      end
    end

    delete "Delete a user" do
      tags "Users"
      description "Deletes your own account. Its token stops working and its open websockets are closed."
      security [ { bearerAuth: [] } ]

      response "204", "deleted" do
        run_test! do
          expect(User.exists?(user.id)).to be(false)

          get "/users/#{user.id}", headers: { "Authorization" => "Bearer #{issued.token}" }

          expect(response).to have_http_status(:unauthorized)
          expect(json_body["error"]["code"]).to eq("invalid_token")
        end
      end

      response "403", "the id is not yours" do
        schema "$ref" => "#/components/schemas/error"

        let(:id) { other.id }

        run_test! do
          expect(json_body).to eq(forbidden_body)
          expect(User.exists?(other.id)).to be(true)
        end
      end

      response "401", "the token is missing, invalid, expired or revoked" do
        schema "$ref" => "#/components/schemas/error"

        let(:Authorization) { nil }

        run_test! { expect(json_body["error"]["code"]).to eq("unauthenticated") }
      end
    end
  end
end
