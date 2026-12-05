require "swagger_helper"

# Template for documenting an endpoint: this one spec is both the test and the
# Swagger entry for GET /up.
RSpec.describe "Health", type: :request do
  path "/up" do
    get "Health check" do
      tags "Health"
      produces "application/json"

      response "200", "app is up" do
        schema type: :object,
               required: %w[ status timestamp ],
               properties: {
                 status: { type: :string, enum: [ "up" ] },
                 timestamp: { type: :string, format: "date-time" }
               }

        run_test! do |response|
          expect(JSON.parse(response.body)["status"]).to eq("up")
        end
      end

      response "500", "app is down" do
        schema type: :object,
               required: %w[ status timestamp ],
               properties: {
                 status: { type: :string, enum: [ "down" ] },
                 timestamp: { type: :string, format: "date-time" }
               }

        before do
          allow_any_instance_of(Rails::HealthController).to receive(:render_up).and_raise(StandardError)
        end

        run_test! do |response|
          expect(JSON.parse(response.body)["status"]).to eq("down")
        end
      end
    end
  end
end
